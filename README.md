# droidian-graphics-addon

The graphics stack built for two Droidian phone ports, [stone-droidian](https://github.com/alpha-liu-01/stone-droidian) (Redmi Note 12 5G) and spacewar-droidian (Nothing Phone (1)), as an addon any Droidian phone can install with apt:

- **Compositor fixes** for phoc's hwcomposer backend: 120 Hz frame pacing (no wait on the previous present fence, frames scheduled by the measured vsync), screenshots without the power menu in them and on power + volume down, Android buffers kept alive until their EGLImage is gone and given one EGLImage for their life, quarter-turned buffers the right way up, and upstream phoc's fix for a heap corruption when an app toggles keep-screen-on quickly (it crashed the session, often inside Adreno's driver).
- **X11 programs on the GPU** through Xwayland (a glamor backend for libhybris with DRI3), with flips for opaque windows.
- On **Qualcomm phones** (Adreno GPU on the KGSL driver): Vulkan 1.3 through Mesa's Turnip, zero-copy on Wayland; OpenGL 4.6 through Zink (automatic on X11, `zink-run` on Wayland); the GPU governor tuned for 120 Hz; a quick settings tile that switches between the panel's refresh rates.
- **Tools** that report what works (`droidian-graphics-check`) and measure the GPU, X11 flips and gralloc's buffer layout.

Nothing in it is specific to one phone: the GPU's node, the refresh rates and the panel size are read on the phone at boot. The camera cutout stays in each device's adaptation.

## Tested

| Phone | GPU | Result |
|---|---|---|
| Nothing Phone (1), Droidian 101 | Adreno 642L | all paths: Vulkan on Wayland (≈120 fps, zero-copy) and X11 (every frame flipped), OpenGL 4.6 on both, the tile at 60, 90 and 120 Hz |
| Redmi Note 12 5G | Adreno 619 | the same packages, built on the phone before this addon existed (stone-droidian); not yet installed from the addon |

## Install

The packages are built for Droidian 101 (Debian 13), with the wlroots, phoc, phosh and Xwayland versions it ships.

1. Download `droidian-graphics-addon-repo-v1.tar.gz` from the [latest release](https://github.com/alpha-liu-01/droidian-graphics-addon/releases/latest) (or build it, below), and unpack it on the phone: `sudo tar -xzf droidian-graphics-addon-repo-v1.tar.gz -C /var/local`.
2. `sudo DRY_RUN=1 sh /var/local/droidian-graphics-addon-repo/install.sh /var/local/droidian-graphics-addon-repo` shows what apt would do; without `DRY_RUN=1` it installs, after asking. It stops if apt would remove anything.
3. Restart the session (`sudo systemctl restart phosh.service`; open apps close), then run `droidian-graphics-check` as the user.

`docs/porting.md` has the details, the per-device steps and the usual warnings.

## Build

On an x86 PC with Docker, in an arm64 Droidian container under qemu, from upstream sources pinned in `packages/*/source`:

```
sudo apt install qemu-user-binfmt          # once
# once: build/apt-transport-droidian_arm64.deb from a Droidian phone (docs/porting.md)
sh build/build.sh wlroots phoc phosh xwayland mesa-vulkan-turnip-kgsl \
    phosh-refresh-rate-quick-setting droidian-graphics-config \
    droidian-graphics-tools droidian-graphics-addon
sh build/make-repo.sh                      # out/repo/ and lock/addon-debs.lock
```

## With an AI assistant

`AGENTS.md` tells an agent how to survey a new phone, read the results, and change the addon, and what it must ask before doing.

## Documents

- `docs/design.md`: what it carries, what differs between phones and how it is found.
- `docs/porting.md`: install, per-device steps, rebuild.
- `NOTICE`: licences (MIT for this repository's own files; GPL-3.0 and others for the patches to projects under them).
