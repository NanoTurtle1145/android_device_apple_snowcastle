#!/vendor/bin/sh
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# snowcastle_postboot.sh - deferred bring-up, runs once on sys.boot_completed=1.
#
# Loads the compatible kernel module set: the modules shipped in vendor_dlkm are
# built from a different kernel and get rejected with a struct module size
# mismatch, so the audio codecs/amps never probe at boot.
#
# NOTE: graphics is deliberately NOT touched here. Overlaying /system/lib64 at
# runtime is safe only when done by hand on a fully booted system; from init it
# raced with linker/service startup and left SurfaceFlinger unable to link.
# Use enable_gpu.sh manually when hardware rendering is wanted.

export PATH=/system/bin:/vendor/bin

say() { echo "snowcastle_postboot: $*" > /dev/kmsg 2>/dev/null; }

# Run once even if sys.boot_completed is set again.
[ -e /data/postboot.done ] && exit 0

GPU=
APEXDIR=/apex/org.lineageos.device.graphics.vulkan/lib64

# Give the framework a moment to settle before touching modules.
sleep 5

# ---------------------------------------------------------------- Modules
if [ -d /vendor/mods ]; then
    # Ensure firmware_class searches /vendor/firmware (touch/camera helper scripts
    # may temporarily redirect it to /data/local/tmp/fw, breaking apple-sio/brcm).
    echo -n /vendor/firmware > /sys/module/firmware_class/parameters/path 2>/dev/null

    # 1. Audio chain: virt-dma must come first (apple-sio-dma/rtkit need vchan_*).
    for m in soundcore snd snd-timer snd-pcm snd-pcm-dmaengine snd-soc-core \
             virt-dma apple-sio apple-sio-rtkit apple-sio-dma \
             apple-aop apple-aop-smc apple-aop-spuapp clk-apple-nco clk-apple-aop-audio \
             snd-soc-apple-s8000-mca snd-soc-apple-mca snd-soc-apple-maggie \
             snd-soc-cs35l19 snd-soc-cs42l71 \
             snd-soc-simple-card-utils snd-soc-simple-card; do
        [ -f /vendor/mods/$m.ko ] || continue
        insmod /vendor/mods/$m.ko 2>/dev/null
    done
    say "audio modules loaded, cards: $(tr '\n' ' ' < /proc/asound/cards 2>/dev/null)"
    # The cs35l19 amp defaults to 0 (-204 dB); the speaker stays silent without this.
    tinymix2 -D 0 set "Speaker Volume" 204 2>/dev/null
    # vendor.audio-hal-aidl starts before audio modules are loaded; restart
    # audioserver (which restarts the HAL via audioserver.rc) so both sound
    # cards are discovered automatically on cold boot.
    setprop ctl.restart audioserver 2>/dev/null

    # 2. Wi-Fi chain: pause PCI autoprobe so brcmfmac-wcc is registered before
    # 0000:02:00.0 probes once. Never unbind an active H9P PCIe endpoint.
    if [ -f /vendor/mods/brcmfmac.ko ]; then
        echo 0 > /sys/bus/pci/drivers_autoprobe 2>/dev/null
        for m in rfkill libarc4 cfg80211 mac80211 brcmutil \
                 brcmfmac brcmfmac-wcc brcmfmac-bca brcmfmac-cyw; do
            [ -f /vendor/mods/$m.ko ] || continue
            insmod /vendor/mods/$m.ko 2>/dev/null
        done
        echo 1 > /sys/bus/pci/drivers_autoprobe 2>/dev/null
        if [ -d /sys/bus/pci/devices/0000:02:00.0 ] && [ ! -e /sys/bus/pci/devices/0000:02:00.0/driver ]; then
            echo 0000:02:00.0 > /sys/bus/pci/drivers/brcmfmac/bind 2>/dev/null
        fi
        # rfkill/cfg80211 are pre-loaded in snowcastle_boot.sh so Nl80211Native is
        # already initialized; re-enable Wi-Fi in case boot-time auto-enable failed
        # before wlan0 existed.
        cmd wifi set-wifi-enabled enabled 2>/dev/null
        say "wifi modules loaded"
    fi

    # 3. Bluetooth chain
    for m in bluetooth btbcm hci_uart hci_bcm4377 bnep rfcomm hidp; do
        [ -f /vendor/mods/$m.ko ] || continue
        insmod /vendor/mods/$m.ko 2>/dev/null
    done

    # 4. Camera ISP chain (Orchard kernel)
    if [ -f /vendor/mods/t8010_isp.ko ]; then
        for m in mc videodev videobuf2-common videobuf2-memops videobuf2-v4l2 t8010_isp; do
            [ -f /vendor/mods/$m.ko ] || continue
            insmod /vendor/mods/$m.ko 2>/dev/null
        done
        chmod 666 /dev/video0 /dev/video1 2>/dev/null
        say "camera modules loaded"
    fi
fi

touch /data/postboot.done
say "post-boot done"
