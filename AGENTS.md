# Instructions for AI agents

You are helping put droidian-graphics-addon on a Droidian phone, or changing the addon. Read `docs/design.md` (what it carries and why) and `docs/porting.md` (the steps) first.

## Ground rules

- **Ask before anything that is hard to undo on the phone:** installing or removing packages, flashing, rebooting, restarting the session (it closes open apps). Show the user what apt would do first (`apt-get -s`, or `DRY_RUN=1 sh deploy/install.sh ...`). Never install anything apt says would remove packages without the user's yes: a build dependency once pulled in desktop Qt and removed 29 of Droidian's packages.
- **Never build on the phone.** Builds run in the arm64 container (`build/build.sh`); the phone only installs.
- **Don't guess device facts; read them.** The commands below give each one. Record what you found in the device's repository, not here, unless it is a fact about a GPU family or SoC that helps every device (then add it here and in `docs/porting.md`).
- **Measure before and after a change** with the tools; say what you measured, on which phone, and how.

## Survey a new phone (read only)

Run these on the phone and keep the output:

```
cat /etc/os-release                               # Droidian version
ls -l /dev/kgsl-3d0                               # Adreno on KGSL?
cat /sys/class/kgsl/kgsl-3d0/gpu_model
readlink -f /sys/class/kgsl/kgsl-3d0/devfreq      # the devfreq node's name
cat /sys/class/kgsl/kgsl-3d0/devfreq/governor
lshal 2>/dev/null | grep -i display.config        # refresh-rate interface (may need the container: lxc-attach -n android -- lshal)
head -n1 /sys/class/drm/card*-DSI-*/modes          # panel mode
dpkg-query -W libwlroots12a phoc phosh xwayland   # versions in place, and whose builds
gsettings get org.adishatz.Mps devfreq-blacklist  # as the session's user
```

Then, after installing (with the user's yes): `droidian-graphics-check` and `droidian-graphics-gralloc-probe` as the session's user.

## Interpreting

- Versions in the survey that differ from the pins in `packages/*/source` (`VERSION`) mean a different Droidian base: the addon's builds would replace newer packages with older ones. Rebuild on the new versions first (update `COMMIT` and `VERSION`, check that the patches still apply), don't install the old ones.
- A devfreq node missing from `15_droidian-graphics.gschema.override`: add it (see porting step 1).
- gralloc probe differences: X11 Vulkan will fail on that GPU until Mesa patch 0017 knows its rule; Wayland Vulkan is not affected.
- No `IDisplayConfig`: expected on non-Qualcomm vendors; the tile hides itself.

## Changing the addon

- One package per directory under `packages/`; `build/in-container.sh` documents the `source` file's fields.
- Rebuilt Droidian packages get `VERSION+gfxN`; raise `GFX` for every change, and say what changed in `CHANGES`.
- Patches are `git format-patch` files applied with `patch -p1`, in name order; don't include `debian/changelog` changes in them (the build writes the entry).
- After building: `sh build/make-repo.sh`, commit `lock/addon-debs.lock` with the change.
