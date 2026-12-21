# Design

## Goal

Bring the graphics work done for stone-droidian (Redmi Note 12 5G) and spacewar-droidian (Nothing Phone (1)) to any Droidian phone as one addon:

- installed with apt (`apt install droidian-graphics-addon`) from an apt repository;
- no per-device code: what differs between phones is read on the phone at boot, and the little that can't be read is a short device file;
- built in an arm64 container on a PC, so a porter needs no phone to rebuild it;
- documented twice: a porting guide for a person, and an agent guide (`AGENTS.md`) for an LLM working on a new device.

Out of scope: Android-side graphics (the Waydroid/Andromeda hwcomposer patches), which depend on the Android image and stay with the Android-apps work.

## What it carries

Layers: **H** is any Droidian phone on phoc's hwcomposer backend (Halium); **Q** is Qualcomm with an Adreno GPU on the KGSL kernel driver; **D** is device data.

| Component | What | Layer | Source | On spacewar now |
|---|---|---|---|---|
| libwlroots12a | hwcomposer: no wait on the previous present fence (120 Hz); screencopy before the swap; a YUV program of its own; Android buffers kept alive until their EGLImage is gone; frames scheduled by the measured vsync; one texture and EGLImage per Android buffer for its life (was a new one on every commit) | H | stone `wlroots/0001`–`0007`, spacewar `wlroots/0001` | +stone5+spacewar1 |
| phoc | opaque surfaces drawn without blending (X11 flips); the inverse of the buffer transform (90°/270° buffers); upstream's idle-inhibit fix `ad8fc0e` (an inhibitor destroyed during its D-Bus call left a listener in freed memory: heap corruption, crashes in Adreno's `libgsl.so`) | H | stone `phoc/0001`–`0002`, upstream phoc `ad8fc0e` | +stone2 |
| phosh | screenshots: from the power menu after it closes, power + volume down, a failed one freed | H | stone `phosh/0001`–`0004` | +stone1 |
| xwayland | a glamor backend for libhybris with DRI3 (X11 programs on the GPU), opaque depth-24 windows, flips | H | stone `xwayland/0001`–`0003` | +stone2 |
| mesa-vulkan-turnip-kgsl | Turnip for KGSL under Debian's Vulkan loader: Vulkan 1.3; presents through `android_wlegl`; zero-copy on Wayland; X11 through DRI3 | Q | stone `packages/mesa-vulkan-turnip-kgsl` | not installed (stone's ~stone3 works on the Adreno 642L, tested unpacked) |
| zink-run | OpenGL 4.6 for one program, on Zink over Turnip (Debian's Mesa) | Q | stone `overlay/usr/bin/zink-run` | no |
| GPU governor | `msm-adreno-tz` `mod_percent` 200 at boot; mobile-power-saver leaves the GPU's governor alone | Q | stone and spacewar `gpu-governor.sh` | yes, hard-coded node |
| refresh rate | quick settings tile and the saved rate applied before phoc starts, through Qualcomm's `vendor.display.config@2.0::IDisplayConfig` | Q | stone and spacewar tile, `display-mode.py`, spacewar `refresh-rate-apply.sh` | yes, spacewar-named |
| phosh nice limit | `LimitNICE=-20` (binder raises phoc's thread priority) | H | stone `phosh.service.d/20-stone-nice.conf` | no |
| free-memory reserve | `vm.extra_free_kbytes` as stock Android computes it from the display size (GPU allocations failed under file-cache pressure) | H | stone `60-stone-extra-free-kbytes.conf` (fixed value) | no |
| cutout | `halium.json` for phosh's top bar | D | each device's overlay | yes (device file) |
| tools | GPU busy and clock measurement, X11 Present flip counter, gralloc row-pitch probe, a report of what works | H/Q | stone `tools/stone-gpumeasure.py`, `stone-presentwatch.py` | no |

## What differs between phones, and how the addon finds it

| Thing | How it is found | Fallback |
|---|---|---|
| The GPU's devfreq node | `/sys/class/kgsl/kgsl-3d0/devfreq` (its name varies: `3d00000.qcom,kgsl-3d0` on SM7325, `5900000.qcom,kgsl-3d0` on SM6375) | none needed on KGSL |
| Whether `mod_percent` exists | the node, under `msm-adreno-tz` | skipped |
| Refresh rates | `IDisplayConfig` configs (`display-mode.py list`) | no tile when the interface is missing |
| Display size for the memory reserve | the composer's active config, or the DRM connector's mode | Android's default reserve |
| Turnip support | Mesa's device table, checked by `vulkaninfo` in the report | the package stays installed but unused |
| gralloc's row pitch (X11 buffers, Mesa 0017) | the probe tool, once per GPU family; measured the same on Adreno 619 and 750 | the X11 swapchain copies instead of sharing |
| The cutout | the device file (Android's `config_mainBuiltInDisplayCutout`) | phosh's default bar |

mobile-power-saver's lists are replaced, not merged, by each override file, per key. The addon sets only `devfreq-blacklist`, with every known KGSL node name; a device's own override must then not set that key.

## Packages

- Rebuilt Droidian packages, version suffix `+gfxN` on Droidian's version: `libwlroots12a`, `phoc`, `phosh` (and its binary siblings), `xwayland`.
- Own packages: `mesa-vulkan-turnip-kgsl`, `phosh-refresh-rate-quick-setting` (no device name in it), `droidian-graphics-config` (the boot-time probe, governor, refresh-rate apply, nice limit, memory reserve, `zink-run`, mobile-power-saver override), `droidian-graphics-tools`.
- `droidian-graphics-addon`: the meta-package depending on all of them.
- The apt repository: a flat repository made with `apt-ftparchive`, served from a directory (`file:`) to start; pinned at 1005, above Droidian's 1002 and device repositories' 1003, so the rebuilt packages win. Turnip and the tile are hard dependencies of the meta-package: Droidian installs no recommendations.

## Build

- An arm64 container: Debian 13 (trixie), Droidian's repository (`releases.droidian.org` `rolling`, with `apt-transport-droidian`) and the same `next` pins the phones use, plus build tools. Runs on an x86 PC through qemu (binfmt).
- One script per package: fetch the source at a pinned commit, apply the patches, `dpkg-buildpackage -b`, and put the result into the repository.
- A lock file records every output's SHA256, as the device repositories' `*-debs.lock` do.

## Phases

1. The PC's arm64 support (qemu binfmt, once) and the build container.
2. The rebuilt packages from the existing patches, compared with what runs on spacewar.
3. The config package and the tile without device names; the probe.
4. Turnip, Zink and the X11 GPU path on spacewar, checked with the tools.
5. The repository and the meta-package; spacewar switched from its own copies to the addon.
6. The porting guide and `AGENTS.md`.
7. stone switched to the addon (needs the stone phone).
