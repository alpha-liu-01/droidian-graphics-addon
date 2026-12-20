# Build container: Droidian 101's base (Debian 13 trixie) for arm64, with
# Droidian's repository as the phones have it, plus build tools. On an x86
# PC it runs through qemu (binfmt; README of this directory).
FROM --platform=linux/arm64 debian:trixie
ENV DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
COPY droidian.gpg /etc/apt/trusted.gpg.d/droidian.gpg
# Droidian's server serves its index only to its own apt method
# (apt-transport-droidian, taken from a phone: apt-get download), and the
# phones take every package, Debian's too, from Droidian's snapshot.
COPY apt-transport-droidian_arm64.deb /tmp/
RUN dpkg -i /tmp/apt-transport-droidian_arm64.deb && rm /tmp/apt-transport-droidian_arm64.deb \
 && rm -f /etc/apt/sources.list.d/debian.sources /etc/apt/sources.list \
 && printf 'Types: deb\nURIs: droidian+http://releases.droidian.org/\nSuites: rolling\nComponents: main\nSigned-By: /etc/apt/trusted.gpg.d/droidian.gpg\n' \
        > /etc/apt/sources.list.d/droidian-snapshot.sources
COPY apt-preferences/ /etc/apt/preferences.d/
RUN apt-get update \
 && apt-get dist-upgrade -y --allow-downgrades \
 && apt-get install -y --no-install-recommends build-essential devscripts \
        equivs fakeroot git quilt ca-certificates apt-utils curl \
 && apt-get clean
WORKDIR /work
