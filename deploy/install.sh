#!/bin/sh
# Install droidian-graphics-addon on a Droidian phone, from a copy of the
# repository on the phone (or a URL).
#   sudo sh install.sh /path/to/repo      (the directory make-repo.sh made)
#   sudo sh install.sh https://.../repo   (a repository served over HTTP)
# It adds the repository as an apt source, pins it above Droidian's
# (priority 1003: Droidian pins its own at 1002, and above 1000 apt also
# replaces a newer-versioned build of the same package), shows what apt would
# do, and installs droidian-graphics-addon after asking. Then a restart of the
# session (or a reboot) loads the new compositor. DRY_RUN=1: only show.
set -eu
SRC=${1:?usage: install.sh REPOSITORY_DIR_OR_URL}
[ "$(id -u)" = 0 ] || { echo "run as root (sudo)" >&2; exit 1; }
case $SRC in
http://*|https://*) URI=$SRC; OPT="" ;;
*) URI="file:$(cd "$SRC" && pwd)"; OPT="[trusted=yes] " ;;
esac
echo "deb ${OPT}${URI} ./" > /etc/apt/sources.list.d/droidian-graphics-addon.list
cat > /etc/apt/preferences.d/60-droidian-graphics-addon <<'PIN'
# droidian-graphics-addon: its builds win over Droidian's (1002) and over
# other local builds of the same packages.
Package: *
Pin: release o=droidian-graphics-addon
Pin-Priority: 1003
PIN
apt-get update -q -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/droidian-graphics-addon.list \
    -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0
echo "== what apt would do:"
apt-get -s install droidian-graphics-addon | grep -E '^(Inst|Remv|Conf)|upgraded|newly'
if apt-get -s install droidian-graphics-addon | grep -q '^Remv'; then
    echo "apt would REMOVE packages (above); stopping. Check the list before installing by hand." >&2
    exit 1
fi
[ "${DRY_RUN:-0}" = 1 ] && exit 0
printf 'Install? [y/N] '
read -r a
case $a in y|Y|yes) ;; *) echo "not installed"; exit 0 ;; esac
apt-get install -y droidian-graphics-addon
echo "installed. Restart the session (systemctl restart phosh.service; open apps close) or reboot, then run droidian-graphics-check as the user."
