#!/bin/sh
# Build packages in the arm64 build container.
#   build/build.sh PACKAGE...     (names of directories under packages/)
# Environment:
#   ADDON_CACHE  source cache (git mirrors, source packages); default
#                $HOME/.cache/droidian-graphics-addon
#   ADDON_OUT    results; default ./out
# Once per PC: arm64 emulation (Ubuntu/Debian: apt install qemu-user-binfmt),
# then the container: docker build --platform linux/arm64 -t droidian-gfx-build:trixie-arm64 build/
set -eu
HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(dirname "$HERE")
CACHE=${ADDON_CACHE:-$HOME/.cache/droidian-graphics-addon}
OUT=${ADDON_OUT:-$ROOT/out}
IMAGE=droidian-gfx-build:trixie-arm64
mkdir -p "$CACHE" "$OUT"
# Droidian's server gives its packages only to its own apt method, which is
# not redistributed here: copy it from a Droidian phone once.
if [ ! -f "$HERE/apt-transport-droidian_arm64.deb" ]; then
    cat >&2 <<MSG
error: build/apt-transport-droidian_arm64.deb is missing. On a Droidian phone:
    apt-get download apt-transport-droidian
and copy the file here under that name (docs/porting.md, Rebuild).
MSG
    exit 1
fi
docker image inspect "$IMAGE" >/dev/null 2>&1 ||
    docker build -q --platform linux/arm64 -t "$IMAGE" "$HERE" >/dev/null
for pkg in "$@"; do
    echo "== $pkg"
    mkdir -p "$OUT/logs"
    docker run --rm --platform linux/arm64 \
        -v "$ROOT:/addon:ro" -v "$CACHE:/cache" -v "$OUT:/out" \
        -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
        "$IMAGE" sh /addon/build/in-container.sh "$pkg" > "$OUT/logs/$pkg.log" 2>&1 ||
        { tail -n 40 "$OUT/logs/$pkg.log" >&2; echo "error: $pkg failed, see $OUT/logs/$pkg.log" >&2; exit 1; }
    tail -n 20 "$OUT/logs/$pkg.log" | grep -E '\.deb$' || true
done
