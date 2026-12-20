#!/bin/sh
# Keep free memory for the GPU, as stock Android does (droidian-graphics-addon;
# from stone-droidian, its docs/roadmap-05-hardware.md item 16).
#
# Qualcomm's post-boot script sets vm.watermark_scale_factor to 1 and leaves
# vm.extra_free_kbytes to Android's system_server, which under Halium nobody
# runs; only about 11 MB stayed free, and with large downloads in the file
# cache the compositor's atomic GPU allocations failed
# (kgsl_ioctl_gpuobj_import) and processes stalled in direct reclaim.
# Android's ProcessList reserves three screens' worth of 32-bit pixels:
# width * height * 4 * 3 / 1024 kB. The size is the panel's first DRM mode.
# DROIDIAN_GRAPHICS_EXTRA_FREE_KBYTES in /etc/default/droidian-graphics
# overrides it; 0 leaves the setting alone.
[ -r /etc/default/droidian-graphics ] && . /etc/default/droidian-graphics
KB=${DROIDIAN_GRAPHICS_EXTRA_FREE_KBYTES:-}
if [ -z "$KB" ]; then
    for m in /sys/class/drm/card*-DSI-*/modes /sys/class/drm/card*-*/modes; do
        mode=$(head -n 1 "$m" 2>/dev/null) && [ -n "$mode" ] && break
    done
    w=${mode%%x*}; h=${mode#*x}; h=${h%%[!0-9]*}; mode=${w}x$h
    case "$w$h" in
    ''|*[!0-9]*) echo "memory-reserve: no panel mode found; nothing to do"; exit 0 ;;
    esac
    KB=$((w * h * 4 * 3 / 1024))
fi
[ "$KB" = 0 ] && exit 0
if [ ! -w /proc/sys/vm/extra_free_kbytes ]; then
    echo "memory-reserve: this kernel has no vm.extra_free_kbytes; nothing to do"
    exit 0
fi
echo "$KB" > /proc/sys/vm/extra_free_kbytes
echo "memory-reserve: vm.extra_free_kbytes $(cat /proc/sys/vm/extra_free_kbytes)${mode:+ (panel $mode)}"
