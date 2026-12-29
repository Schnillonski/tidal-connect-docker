# The Tidal program was built for Debian/Raspbian 9 ("stretch") on 32-bit ARM. Its libraries come from
# Debian's archive, with signatures checked by apt. Packages are only unpacked, nothing from them runs
# during the build, so this builds on any machine, without emulation.
FROM debian:bookworm-slim AS rootfs

RUN apt-get update && apt-get install -y --no-install-recommends \
      binutils ca-certificates curl debian-archive-keyring mmdebstrap

RUN mmdebstrap --mode=root --variant=extract --architectures=armhf \
      --keyring=/usr/share/keyrings/debian-archive-removed-keys.gpg \
      --aptopt='Acquire::Check-Valid-Until "false"' \
      --dpkgopt='path-exclude=/usr/share/man/*' \
      --dpkgopt='path-exclude=/usr/share/locale/*' \
      --include='bash,coreutils,grep,sed,procps,libc-bin,ncurses-base,base-passwd' \
      --include='alsa-utils,tmux' \
      --include='libavformat57,libflac++6v5,libportaudio2,libavahi-client3,libstdc++6,libncursesw5' \
      --include='libgssapi-krb5-2,libidn11,libldap-2.4-2,librtmp1,libssh2-1,zlib1g' \
      stretch /rootfs \
      'deb http://archive.debian.org/debian stretch main' \
      'deb http://archive.debian.org/debian-security stretch/updates main'

# The program also needs libssl1.0.0, and a libcurl3 that uses it, both from Debian 8 ("jessie"). The keys
# that signed Debian 8 have expired, so these are pinned by the checksums from its signed package list.
RUN cd /tmp \
 && get() { curl -fsSL --retry 3 -o "$1" "https://snapshot.debian.org/archive/debian-security/$3" && echo "$2  $1" | sha256sum -c - && dpkg-deb -x "$1" /rootfs; } \
 && get libssl.deb 64a3698b932d1b70b9dfbcce629b0464680f63b0fd0fe779681ecb6792f11aab \
      20190925T215334Z/pool/updates/main/o/openssl/libssl1.0.0_1.0.1t-1%2Bdeb8u12_armhf.deb \
 && get libcurl.deb e34ad38226ab2eeec0f55cbc6616bccf02c8b69c8318fb14dbe10e69bd242a51 \
      20190913T112238Z/pool/updates/main/c/curl/libcurl3_7.38.0-4%2Bdeb8u16_armhf.deb

# What the packages' install scripts would have done, with today's root certificates
RUN cp /rootfs/usr/share/base-passwd/passwd.master /rootfs/etc/passwd \
 && cp /rootfs/usr/share/base-passwd/group.master /rootfs/etc/group \
 && cp /rootfs/usr/share/libc-bin/nsswitch.conf /rootfs/etc/nsswitch.conf \
 && mkdir -p /rootfs/etc/ssl /rootfs/usr/share \
 && rm -rf /rootfs/etc/ssl/certs /rootfs/usr/share/ca-certificates \
 && cp -a /etc/ssl/certs /rootfs/etc/ssl/ \
 && cp -a /usr/share/ca-certificates /rootfs/usr/share/

COPY Docker/src/bin/ /rootfs/app/ifi-tidal-release/bin/
COPY Docker/src/pa_devs/ Docker/src/play /rootfs/app/ifi-tidal-release/
COPY Docker/src/id_certificate /rootfs/app/ifi-tidal-release/id_certificate
COPY Docker/src/licenses /rootfs/app/ifi-tidal-release/licenses
COPY Docker/entrypoint.sh /rootfs/
COPY Docker/check-libraries.sh /
RUN chmod a+x /rootfs/entrypoint.sh /rootfs/app/ifi-tidal-release/bin/* \
 && bash /check-libraries.sh /rootfs /rootfs/app/ifi-tidal-release/bin/* /rootfs/usr/bin/tmux /rootfs/usr/bin/amixer

FROM scratch
COPY --from=rootfs /rootfs /
ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    PA_ALSA_PLUGHW=1 \
    LC_CTYPE=C.UTF-8
WORKDIR /app/ifi-tidal-release
ENTRYPOINT ["/entrypoint.sh"]
