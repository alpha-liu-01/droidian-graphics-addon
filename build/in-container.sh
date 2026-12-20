#!/bin/sh
# Build one package inside the build container (build/build.sh starts it).
#   /addon  this repository (read-only)
#   /cache  sources: git repositories (<name>.git) and files (<package>/)
#   /out    results: /out/<package>/*.deb and SHA256SUMS
# Usage: in-container.sh PACKAGE
#
# packages/<package>/source (shell variables) says where the source is:
#   KIND=git     URL, COMMIT (TAG: fetch only that tag, shallow), SUBPROJECTS
#                (meson wraps as "dir=url@commit" lines)
#   KIND=dsc     a Debian source package: DSC, FILES ("name sha256" lines),
#                URLBASE to fetch them from
#   KIND=native  the package directory itself is the source
# and, for all kinds:
#   EXTRA        files put next to the source: "name sha256 url" lines
#   DEBIAN_DIR   yes: packages/<package>/debian replaces the source's debian/
#   CHECK        yes: run the package's build-time tests (default: nocheck)
#   VERSION, GFX a rebuilt Droidian package becomes VERSION+gfxGFX, with
#                CHANGES as its changelog entry (VERSION: the version
#                Droidian ships, which its CI writes; default the source's)
# packages/<package>/patches/*.patch are applied in order (patch -p1).
set -eu
PKG=$1
P=/addon/packages/$PKG
# The cache belongs to the user on the PC; the container is root.
git config --global --add safe.directory "*"
[ -f "$P/source" ] || { echo "no $P/source" >&2; exit 1; }
KIND= NAME= URL= COMMIT= TAG= SUBPROJECTS= DSC= FILES= URLBASE= EXTRA=
DEBIAN_DIR= CHECK= VERSION= GFX= CHANGES=
. "$P/source"
W=/work/$PKG
rm -rf "$W" && mkdir -p "$W"

mirror() { # name url [tag]: make sure /cache/<name>.git exists
    [ -d "/cache/$1.git" ] && return 0
    if [ -n "${3:-}" ]; then
        git clone -q --bare --depth 1 --branch "$3" "$2" "/cache/$1.git"
    else
        git clone -q --mirror "$2" "/cache/$1.git"
    fi
}

fetch_file() { # dir name sha256 url: a checked file in /cache/<dir>/
    mkdir -p "/cache/$1"
    [ -f "/cache/$1/$2" ] || curl -fsSL -o "/cache/$1/$2" "$4"
    echo "$3  /cache/$1/$2" | sha256sum -c --quiet -
}

case $KIND in
git)
    mirror "$NAME" "$URL" "$TAG"
    if ! git -C "/cache/$NAME.git" cat-file -e "$COMMIT^{commit}" 2>/dev/null; then
        if [ -n "$TAG" ]; then
            git -C "/cache/$NAME.git" fetch -q --depth 1 origin "refs/tags/$TAG:refs/tags/$TAG"
        else
            git -C "/cache/$NAME.git" fetch -q origin
        fi
    fi
    git clone -q "/cache/$NAME.git" "$W/src"
    git -C "$W/src" -c advice.detachedHead=false checkout -q "$COMMIT"
    echo "$SUBPROJECTS" | while read -r sp; do
        [ -n "$sp" ] || continue
        dir=${sp%%=*}; rest=${sp#*=}; url=${rest%@*}; rev=${rest##*@}
        mirror "$dir" "$url"
        git clone -q "/cache/$dir.git" "$W/src/subprojects/$dir"
        git -C "$W/src/subprojects/$dir" -c advice.detachedHead=false checkout -q "$rev"
    done
    ;;
dsc)
    echo "$FILES" | while read -r f sum; do
        [ -n "$f" ] || continue
        fetch_file "$NAME" "$f" "$sum" "$URLBASE/$f"
    done
    (cd "$W" && dpkg-source -q -x "/cache/$NAME/$DSC" src)
    ;;
native)
    mkdir -p "$W/src"
    (cd "$P" && tar -cf - --exclude=./source --exclude=./patches .) | tar -xf - -C "$W/src"
    ;;
*)
    echo "unknown KIND $KIND" >&2; exit 1 ;;
esac

cd "$W/src"
echo "$EXTRA" | while read -r f sum url; do
    [ -n "$f" ] || continue
    fetch_file "$PKG" "$f" "$sum" "$url"
    cp "/cache/$PKG/$f" .
done
if [ "$DEBIAN_DIR" = yes ]; then
    rm -rf debian
    cp -r "$P/debian" debian
fi
for p in "$P"/patches/*.patch; do
    [ -f "$p" ] || continue
    echo "patch: $(basename "$p")"
    patch -p1 --quiet --no-backup-if-mismatch < "$p"
done

if [ -n "$GFX" ]; then
    VER=${VERSION:-$(dpkg-parsechangelog -S Version)}+gfx$GFX
    export DEBFULLNAME="droidian-graphics-addon" DEBEMAIL="build@localhost"
    dch -b -v "$VER" -D unstable "droidian-graphics-addon:"
    echo "$CHANGES" | while read -r line; do
        [ -n "$line" ] && dch -a "$line"
    done
fi
echo "version: $(dpkg-parsechangelog -S Version)"

apt-get update -qq
mk-build-deps -i -r -t "apt-get -y -q --no-install-recommends" debian/control > "$W/build-deps.log" 2>&1 ||
    { tail -n 30 "$W/build-deps.log" >&2; exit 1; }

if [ "$CHECK" = yes ]; then
    export DEB_BUILD_OPTIONS="parallel=$(nproc)" DEB_BUILD_PROFILES="nodoc"
else
    export DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" DEB_BUILD_PROFILES="nocheck nodoc"
fi
dpkg-buildpackage -b -us -uc

O=/out/$PKG
rm -rf "$O" && mkdir -p "$O"
cp ../*.deb "$O/"
(cd "$O" && sha256sum *.deb > SHA256SUMS && cat SHA256SUMS)
# Hand the results and the cache back to the user who started the build.
[ -n "${HOST_UID:-}" ] && chown -R "$HOST_UID:${HOST_GID:-$HOST_UID}" "$O" /cache
true
