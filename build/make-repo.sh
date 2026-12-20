#!/bin/sh
# Make the addon's apt repository from the built packages, and its lock file.
#   build/make-repo.sh            (ADDON_OUT as for build.sh; default ./out)
# Result: $ADDON_OUT/repo/ (a flat repository: the .debs, Packages.gz,
# Release with Origin droidian-graphics-addon), and lock/addon-debs.lock in
# this repository (name version sha256 file, one line per package).
# Debug symbol packages are left out.
set -eu
HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ROOT=$(dirname "$HERE")
OUT=${ADDON_OUT:-$ROOT/out}
R=$OUT/repo
rm -rf "$R" && mkdir -p "$R"
find "$OUT" -mindepth 2 -maxdepth 2 -name '*.deb' ! -name '*-dbgsym_*' ! -path "$R/*" -exec cp {} "$R/" \;
cd "$R"
# apt-ftparchive runs in the build container, which has apt-utils.
docker run --rm --platform linux/arm64 -v "$R:/repo" -w /repo droidian-gfx-build:trixie-arm64 sh -c '
apt-ftparchive packages . > Packages
gzip -9kn Packages
apt-ftparchive -o APT::FTPArchive::Release::Origin=droidian-graphics-addon \
    -o APT::FTPArchive::Release::Label=droidian-graphics-addon \
    -o APT::FTPArchive::Release::Suite=stable \
    -o APT::FTPArchive::Release::Architectures="arm64 all" release . > Release
chown -R '"$(id -u):$(id -g)"' .'
mkdir -p "$ROOT/lock"
{
    echo "# droidian-graphics-addon packages (build/make-repo.sh). Format: name version sha256 file."
    for f in *.deb; do
        printf '%s %s %s %s\n' "$(dpkg-deb -f "$f" Package)" "$(dpkg-deb -f "$f" Version)" \
            "$(sha256sum "$f" | cut -d' ' -f1)" "$f"
    done
} > "$ROOT/lock/addon-debs.lock"
echo "repository: $R ($(ls *.deb | wc -l) packages); lock: lock/addon-debs.lock"
