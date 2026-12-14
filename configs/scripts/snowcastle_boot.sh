#!/vendor/bin/sh
# SPDX-FileCopyrightText: The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# snowcastle_boot.sh - early bring-up (post-fs-data).
#
# Only do work that must happen before the framework starts AND is known to be
# safe: nothing here touches the graphics stack, and no kernel modules are
# loaded (doing that during post-fs-data raced with zygote/system_server and
# made init reboot the device).

export PATH=/system/bin:/vendor/bin

say() { echo "snowcastle_boot: $*" > /dev/kmsg 2>/dev/null; }

# ---------------------------------------------------------------- Touch
# apple-z2 is built into the kernel and probes before /vendor is mounted, so the
# firmware request fails and the device stays unbound. Rebinding it now works.
DRV=/sys/bus/spi/drivers/apple-z2
if [ -d "$DRV" ]; then
    if [ -e "$DRV/spi2.0" ]; then
        say "touch already bound"
    else
        say "rebinding spi2.0 for touch firmware"
        echo -n spi2.0 > "$DRV/bind" 2>/dev/null || say "spi2.0 bind failed"
    fi
fi

# ---------------------------------------------------------------- CPU
for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq; do
    [ -w "$f" ] && echo 1200000 > "$f" 2>/dev/null
done

say "early boot done: input=$(ls /dev/input/ | tr '\n' ' ')"
