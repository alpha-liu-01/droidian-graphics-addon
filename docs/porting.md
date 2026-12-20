# Porting guide

How to put droidian-graphics-addon on another Droidian phone, and how to rebuild it.

## Does it apply to your phone?

| Your phone | What you get |
|---|---|
| Any Droidian phone with phosh on phoc's hwcomposer backend (Halium) | the compositor fixes (wlroots, phoc, phosh), X11 programs on the GPU through Xwayland, the nice limit, the memory reserve, the tools |
| ... with a Qualcomm SoC and an Adreno GPU on the KGSL driver (`/dev/kgsl-3d0` exists) | also Turnip (Vulkan 1.3), `zink-run` (OpenGL 4.6), the GPU governor |
| ... whose composer serves `vendor.display.config@2.0::IDisplayConfig` (`lshal` lists it; most Qualcomm vendors do) | also the refresh-rate tile and the saved rate at boot |

The packages are built for Droidian 101 (Debian 13 trixie) with the versions of wlroots, phoc, phosh and Xwayland Droidian ships there. On another Droidian base, rebuild (below) after updating the pins in `packages/*/source`.

Turnip needs Mesa to know the GPU: Adreno 6xx and 7xx are covered (tested: 619, 642L, 750). `droidian-graphics-check` shows whether Vulkan comes up.

## Install

1. Get the repository: download `droidian-graphics-addon-repo-vN.tar.gz` from the GitHub releases (it holds the repository and `install.sh`), build it (below), or copy a built one (`out/repo/`) to the phone, for example to `/var/local/droidian-graphics-addon-repo` (not under `/root`: apt reads it as its own user).
2. On the phone, as root: `DRY_RUN=1 sh deploy/install.sh /var/local/droidian-graphics-addon-repo` shows what apt would do. It stops if apt would remove anything.
3. The same without `DRY_RUN=1` installs, after asking.
4. Restart the session (`systemctl restart phosh.service`; open apps close) or reboot.
5. As the session's user: `droidian-graphics-check`. Each line says OK, WARN or MISSING; see below for the usual WARNs.

If your device repository already carries its own builds of wlroots, phoc, phosh or Xwayland, the addon's pin (1005) replaces them. If yours have patches the addon lacks, add them to `packages/<name>/patches/` and rebuild instead.

## Per-device steps

Most of it is found on the phone at boot. These are the steps that are not:

1. **The GPU's devfreq node name.** `readlink -f /sys/class/kgsl/kgsl-3d0/devfreq` gives it. If `droidian-graphics-check` says it is not in mobile-power-saver's `devfreq-blacklist`, add it to `15_droidian-graphics.gschema.override` (and send it upstream to this repository). If your device's own override sets `devfreq-blacklist`, remove that key there: an override replaces a key's whole list.
2. **gralloc's row pitch (X11 programs on Turnip).** As the session's user: `droidian-graphics-gralloc-probe`. If a width differs from the rule, X11 swapchains will be refused by Xwayland; Mesa patch `0017` then needs your GPU's rule.
3. **The camera cutout.** phosh's top bar uses `/usr/lib/droidian/device/phosh-notch/halium.json` from your device adaptation: the panel size in pixels and millimetres, `border-radius`, and the cutout as an SVG path, from Android's `config_mainBuiltInDisplayCutout` (the vendor's or LineageOS's framework overlay). This is device data and stays in your device repository.
4. **Values to override** in `/etc/default/droidian-graphics`, if the defaults don't suit: `DROIDIAN_GRAPHICS_MOD_PERCENT` (default 200; 0 leaves the governor alone), `DROIDIAN_GRAPHICS_EXTRA_FREE_KBYTES` (default from the panel size; 0 leaves it alone).

## Usual WARNs

- `mod_percent 100`: the governor service did not run, or something switched the GPU's governor (mobile-power-saver without the node in its blacklist: step 1).
- `no Qualcomm display config interface`: no tile; the panel stays at the composer's start rate.
- `Xwayland offers no DRI3`: Xwayland is not the addon's build, or phoc offers no `android_wlegl`.
- `GLX: llvmpipe`: Turnip is not installed or did not find the GPU.

## Rebuild

On an x86 PC with Docker:

1. Once: arm64 emulation. On Ubuntu or Debian: `sudo apt install qemu-user-binfmt`. Check: `docker run --rm --platform linux/arm64 debian:trixie uname -m` prints `aarch64`.
2. Once: Droidian's apt method. Droidian's server serves its packages only to its own apt method (`apt-transport-droidian`), which this repository does not redistribute. On a Droidian phone, `apt-get download apt-transport-droidian`, and copy the file to `build/apt-transport-droidian_arm64.deb`. Droidian's signing key (`build/droidian.gpg`, the phone's `/etc/apt/trusted.gpg.d/droidian.gpg`) is included; refresh it if Droidian changes it.
3. `sh build/build.sh PACKAGE...` (or all: the directories under `packages/`). Sources go to `$ADDON_CACHE`, results to `$ADDON_OUT/<package>/`, a log per package to `$ADDON_OUT/logs/`. Under emulation wlroots takes about 10 minutes, Mesa the longest.
4. `sh build/make-repo.sh`: the repository in `$ADDON_OUT/repo/`, and `lock/addon-debs.lock`.

To change a package: edit its `packages/<name>/source` (commit, version, `GFX` for the addon's revision, `CHANGES` for the changelog) or its patches, and rebuild.
