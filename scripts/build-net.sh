#!/bin/bash
# Cross-compiles the networking tools as fully STATIC 32-bit ARM binaries.
# Static = all libraries baked in, so they run on the base image's old
# (2017, glibc 2.26) userland without needing any .so files from it.
#
# Output -> build/net-bin/: wpa_supplicant, wpa_cli, curl, cacert.pem
# Skips work that is already done; delete build/net-bin to force a rebuild.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
N="$ROOT/build/net"          # sources + build trees
SYS="$N/sysroot"             # private "ARM system": static libs + headers land here
OUT="$ROOT/build/net-bin"
HOST=arm-linux-gnueabihf
J=$(nproc)

OPENSSL=openssl-3.5.10; LIBNL=libnl-3.12.0; WPA=wpa_supplicant-2.12
CARES=c-ares-1.34.9;    CURL=curl-8.24.0

step() { printf '\n==> [net] %s\n' "$*"; }

if [ -x "$OUT/wpa_supplicant" ] && [ -x "$OUT/curl" ] && [ -f "$OUT/cacert.pem" ]; then
    step "network tools already built (delete build/net-bin to rebuild)"; exit 0
fi
mkdir -p "$N/dl" "$SYS" "$OUT"; cd "$N"

step "Download sources (official release URLs)"
for u in \
  https://github.com/openssl/openssl/releases/download/$OPENSSL/$OPENSSL.tar.gz \
  https://github.com/thom311/libnl/releases/download/libnl3_12_0/$LIBNL.tar.gz \
  https://w1.fi/releases/$WPA.tar.gz \
  https://github.com/c-ares/c-ares/releases/download/v1.34.9/$CARES.tar.gz \
  https://github.com/curl/curl/releases/download/curl-8_24_0/$CURL.tar.xz \
  https://curl.se/ca/cacert.pem
do f="dl/$(basename "$u")"; [ -s "$f" ] || curl -sfL -o "$f" "$u"; done
for d in $OPENSSL $LIBNL $WPA $CARES $CURL; do [ -d $d ] || tar xf dl/$d.tar.*; done

# ---------------------------------------------------------------------------
step "OpenSSL (TLS for curl, WPA3/SAE crypto for wpa_supplicant)"
if [ ! -f "$SYS/lib/libcrypto.a" ]; then
  ( cd $OPENSSL
    # Paths baked into the binary must be Pi paths (/usr, /etc/ssl), not our build
    # folder. So: configure for /usr, install into a staging dir (DESTDIR), copy to sysroot.
    ./Configure linux-armv4 --cross-compile-prefix=$HOST- --prefix=/usr --libdir=lib \
        --openssldir=/etc/ssl \
        no-shared no-module no-engine no-tests no-docs -Os
    make -s -j$J && make -s install_sw DESTDIR="$N/openssl-dest"
    cp -r "$N/openssl-dest/usr/." "$SYS/" ) > "$N/openssl.log" 2>&1 || { tail -30 "$N/openssl.log"; exit 1; }
fi
export CC=$HOST-gcc AR=$HOST-ar RANLIB=$HOST-ranlib

# ---------------------------------------------------------------------------
step "libnl (netlink library: how wpa_supplicant talks to the kernel's nl80211)"
# libnl's configure insists on pkg-config (only for optional unit-test libs).
# Stub: claims a new-enough version, says "not installed" to every package query.
mkdir -p "$N/bin"
printf '#!/bin/sh\ncase "$1" in --atleast-pkgconfig-version|--version) echo 0.29; exit 0;; esac\nexit 1\n' > "$N/bin/pkg-config"
chmod +x "$N/bin/pkg-config"
if [ ! -f "$SYS/lib/libnl-genl-3.a" ]; then
  ( cd $LIBNL
    PKG_CONFIG="$N/bin/pkg-config" ./configure --host=$HOST --prefix="$SYS" \
        --disable-shared --enable-static --disable-cli --disable-debug CFLAGS=-Os
    make -s -j$J && make -s install ) > "$N/libnl.log" 2>&1 || { tail -30 "$N/libnl.log"; exit 1; }
fi

# ---------------------------------------------------------------------------
step "wpa_supplicant (joins WPA2/WPA3 networks)"
cat > $WPA/wpa_supplicant/.config <<EOF
CONFIG_DRIVER_NL80211=y
CONFIG_LIBNL32=y
LIBNL_INC=$SYS/include/libnl3
CONFIG_TLS=openssl
CONFIG_SAE=y
CONFIG_OWE=y
CONFIG_CTRL_IFACE=y
CONFIG_BACKEND=file
CONFIG_IEEE8021X_EAPOL=y
CONFIG_EAP_PEAP=y
CONFIG_EAP_MSCHAPV2=y
CFLAGS += -Os -I$SYS/include
LDFLAGS += -static -L$SYS/lib
LIBS += -lpthread -ldl
LIBS_p += -lpthread -ldl
LIBS_c += -lpthread
EOF
( cd $WPA/wpa_supplicant && make -s clean && \
  make -s -j$J CC=$CC wpa_supplicant wpa_cli ) > "$N/wpa.log" 2>&1 \
  || { grep -iE "error|undefined" "$N/wpa.log" | head -30; exit 1; }

# ---------------------------------------------------------------------------
step "c-ares (DNS resolver that works inside a static binary)"
if [ ! -f "$SYS/lib/libcares.a" ]; then
  ( cd $CARES
    ./configure --host=$HOST --prefix="$SYS" --disable-shared --enable-static \
        --disable-tests CFLAGS=-Os
    make -s -j$J && make -s install ) > "$N/cares.log" 2>&1 || { tail -30 "$N/cares.log"; exit 1; }
fi

# ---------------------------------------------------------------------------
step "curl (HTTPS downloads for PICO-8's BBS)"
( cd $CURL
  [ -f Makefile ] && make -s distclean >/dev/null 2>&1 || true
  ./configure --host=$HOST --prefix="$SYS" --disable-shared --enable-static \
      --with-openssl="$SYS" --enable-ares="$SYS" \
      --without-libpsl --without-zlib --without-brotli --without-zstd --without-nghttp2 \
      --without-libidn2 --without-libssh2 --disable-ldap --disable-ldaps --disable-rtsp \
      --disable-dict --disable-telnet --disable-tftp --disable-pop3 --disable-imap \
      --disable-smtp --disable-gopher --disable-mqtt --disable-smb --disable-manual --disable-docs \
      --with-ca-bundle=/etc/ssl/certs/ca-certificates.crt --without-ca-path \
      CFLAGS=-Os CPPFLAGS="-I$SYS/include" LDFLAGS="-static -L$SYS/lib" LIBS="-lpthread -ldl"
  make -s -j$J curl_LDFLAGS=-all-static ) > "$N/curl.log" 2>&1 \
  || { grep -iE "error|undefined" "$N/curl.log" | tail -30; exit 1; }

# ---------------------------------------------------------------------------
step "Collect + strip"
cp $WPA/wpa_supplicant/{wpa_supplicant,wpa_cli} $CURL/src/curl "$OUT/"
cp dl/cacert.pem "$OUT/"
$HOST-strip "$OUT"/{wpa_supplicant,wpa_cli,curl}
ls -la "$OUT"
