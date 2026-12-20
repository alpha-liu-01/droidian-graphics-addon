#!/bin/sh
# Install droidian-graphics-addon on a Droidian phone, from a copy of the
# repository on the phone (or a URL).
#   sudo sh install.sh /path/to/repo      (the directory make-repo.sh made;
#                                          not under /root: apt reads it as
#                                          its own user, _apt)
#   sudo sh install.sh https://.../repo   (a repository served over HTTP)
# It adds the repository as an apt source, pins it at 1005: above Droidian's
# own (1002) and above device repositories' pins of their local builds
# (stone-droidian and spacewar-droidian use 1003), and above 1000, so apt
# also replaces a build with a higher version string. It shows what apt would
# do, and installs droidian-graphics-addon after asking. Then a restart of the
# session (or a reboot) loads the new compositor. DRY_RUN=1: only show.
set -eu
SRC=${1:?usage: install.sh REPOSITORY_DIR_OR_URL}
[ "$(id -u)" = 0 ] || { echo "run as root (sudo)" >&2; exit 1; }
case $SRC in
http://*|https://*) URI=$SRC; OPT="" ;;
*) URI="file:$(cd "$SRC" && pwd)"; OPT="[trusted=yes] "
   case $URI in file:/root*) echo "move the repository out of /root (apt reads it as _apt), e.g. to /var/local" >&2; exit 1 ;; esac ;;
esac
echo "deb ${OPT}${URI} ./" > /etc/apt/sources.list.d/droidian-graphics-addon.list
cat > /etc/apt/preferences.d/60-droidian-graphics-addon <<'PIN'
# droidian-graphics-addon: its builds win over Droidian's (1002) and over a
# device repository's local builds of the same packages (1003).
Package: *
Pin: release o=droidian-graphics-addon
Pin-Priority: 1005
PIN
apt-get update -q -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/droidian-graphics-addon.list \
    -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0
# The meta-package, plus every installed package the repository also has
# (wlroots, phoc, phosh and its siblings, Xwayland): installing the
# meta-package alone leaves dependencies that are already satisfied as they
# are, even with a higher pin.
provided=$(cat /var/lib/apt/lists/*droidian-graphics-addon*_Packages 2>/dev/null | sed -n 's/^Package: //p' | sort -u)
PKGS=droidian-graphics-addon
for p in $provided; do
    [ "$p" = droidian-graphics-addon ] && continue
    dpkg-query -W -f '${Status}' "$p" 2>/dev/null | grep -q 'install ok installed' && PKGS="$PKGS $p"
done
echo "== packages: $PKGS"
echo "== what apt would do:"
apt-get -s install $PKGS | grep -E '^(Inst|Remv|Conf)|upgraded|newly'
if apt-get -s install $PKGS | grep -q '^Remv'; then
    echo "apt would REMOVE packages (above); stopping. Check the list before installing by hand." >&2
    exit 1
fi
[ "${DRY_RUN:-0}" = 1 ] && exit 0
printf 'Install? [y/N] '
read -r a
case $a in y|Y|yes) ;; *) echo "not installed"; exit 0 ;; esac
# Replacing a device build with a higher version string counts as a
# downgrade for apt; the list above showed which.
apt-get install -y --allow-downgrades $PKGS
echo "installed. Restart the session (systemctl restart phosh.service; open apps close) or reboot, then run droidian-graphics-check as the user."
