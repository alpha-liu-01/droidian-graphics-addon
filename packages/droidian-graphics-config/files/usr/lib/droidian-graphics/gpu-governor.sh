#!/bin/sh
# Let the Adreno GPU's governor ramp up for 120 Hz (droidian-graphics-addon;
# from stone-droidian, its docs/roadmap-05-hardware.md item 24).
#
# msm-adreno-tz saw the GPU about 60 % busy while the UI scrolled and kept it
# at a low clock, too slow for a frame every 8.3 ms. Its mod_percent (10-1000,
# default 100) scales the busy time it sees; at 200 the GPU ramps up under
# load and still drops to its lowest clock when idle (Adreno 619: 90 to 114
# fps at 120 Hz in a test app). mobile-power-saver must leave this governor
# alone (devfreq-blacklist), as every governor change resets mod_percent.
#
# The devfreq node's name differs between SoCs (3d00000.qcom,kgsl-3d0,
# 5900000.qcom,kgsl-3d0, ...); KGSL links it as kgsl-3d0's devfreq.
# DROIDIAN_GRAPHICS_MOD_PERCENT in /etc/default/droidian-graphics overrides
# the value; 0 leaves the governor alone.
MOD=200
[ -r /etc/default/droidian-graphics ] && . /etc/default/droidian-graphics
MOD=${DROIDIAN_GRAPHICS_MOD_PERCENT:-$MOD}
[ "$MOD" = 0 ] && exit 0
L=/sys/class/kgsl/kgsl-3d0/devfreq
i=0
while [ ! -w "$L/mod_percent" ] && [ $i -lt 60 ]; do
    i=$((i + 1)); sleep 0.5
done
if [ ! -w "$L/mod_percent" ]; then
    echo "gpu-governor: no KGSL devfreq mod_percent (governor: $(cat "$L/governor" 2>/dev/null || echo none)); nothing to do"
    exit 0
fi
echo "$MOD" > "$L/mod_percent"
echo "gpu-governor: $(basename "$(readlink -f "$L")") $(cat "$L/governor") mod_percent $(cat "$L/mod_percent")"
