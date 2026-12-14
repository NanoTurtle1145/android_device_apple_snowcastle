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
    # virt-dma must come first: apple-sio-dma/apple-sio-rtkit need vchan_* symbols.
    for m in soundcore snd snd-timer snd-pcm snd-pcm-dmaengine snd-soc-core \
             virt-dma apple-sio apple-sio-rtkit apple-sio-dma \
             apple-aop apple-aop-smc apple-aop-spuapp clk-apple-nco clk-apple-aop-audio \
             snd-soc-apple-s8000-mca snd-soc-apple-mca snd-soc-apple-maggie \
             snd-soc-cs35l19 snd-soc-cs42l71 \
             snd-soc-simple-card-utils snd-soc-simple-card; do
        [ -f /vendor/mods/$m.ko ] || continue
        insmod /vendor/mods/$m.ko 2>/dev/null
    done
    say "modules loaded, cards: $(tr '\n' ' ' < /proc/asound/cards 2>/dev/null)"
    # The cs35l19 amp defaults to 0 (-204 dB); the speaker stays silent without this.
    tinymix2 -D 0 set "Speaker Volume" 204 2>/dev/null
fi

touch /data/postboot.done
say "post-boot done"
