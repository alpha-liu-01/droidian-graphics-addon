# Build container: Droidian 101's base (Debian 13 trixie) for arm64, with
# Droidian's repository as the phones have it, plus build tools. On an x86
# PC it runs through qemu (binfmt; README of this directory).
FROM --platform=linux/arm64 debian:trixie
ENV DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
COPY droidian.gpg /etc/apt/trusted.gpg.d/droidian.gpg
# Bootstrap Droidian's apt method over plain HTTPS, then use the phones'
# own source line.
RUN printf 'Types: deb\nURIs: https://releases.droidian.org/\nSuites: rolling\nComponents: main\nSigned-By: /etc/apt/trusted.gpg.d/droidian.gpg\n' \
        > /etc/apt/sources.list.d/droidian-bootstrap.sources \
 && apt-get update \
 && apt-get install -y --no-install-recommends apt-transport-droidian ca-certificates \
 && rm /etc/apt/sources.list.d/droidian-bootstrap.sources \
 && printf 'Types: deb\nURIs: droidian+http://releases.droidian.org/\nSuites: rolling\nComponents: main\nSigned-By: /etc/apt/trusted.gpg.d/droidian.gpg\n' \
        > /etc/apt/sources.list.d/droidian-snapshot.sources
COPY apt-preferences/ /etc/apt/preferences.d/
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential devscripts \
        equivs fakeroot git quilt ca-certificates apt-utils \
 && apt-get clean
WORKDIR /work
