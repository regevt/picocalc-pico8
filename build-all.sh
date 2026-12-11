#!/bin/bash
# Builds everything: base system (Buildroot), keyboard driver, boot image, SD card folder.
#
#   ./build-all.sh               build; base system built from source (default)
#   ./build-all.sh --drive-base  use the original image's base/initramfs.cpio.gz instead
#   ./build-all.sh legal-info    also collect licenses + sources of the base system
#   ./build-all.sh clean         delete build/ and out/ first, then build from scratch
#
# Result: out/sdcard/  -> copy its contents to a FAT32 SD card.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"

BASE=buildroot; LEGAL=""
for a in "$@"; do
    case "$a" in
        clean)        echo "Removing build/ and out/ ..."; rm -rf "$ROOT/build" "$ROOT/out" ;;
        --drive-base) BASE=drive ;;
        legal-info)   LEGAL=legal-info ;;
        *) echo "unknown option: $a"; exit 1 ;;
    esac
done

# --- Host tools check --------------------------------------------------------
missing=""
for t in gcc g++ make flex bison bc perl dtc git curl wget xz cpio rsync unzip file patch \
         depmod dpkg-deb arm-linux-gnueabihf-gcc; do
    command -v "$t" >/dev/null || missing="$missing $t"
done
[ -f /usr/include/openssl/ssl.h ] || missing="$missing libssl-dev"
[ -f /usr/include/gelf.h ]        || missing="$missing libelf-dev"
if [ -n "$missing" ]; then
    echo "Missing:$missing"
    echo "Install with:"
    echo "  sudo apt-get install -y gcc g++ make flex bison bc libssl-dev libelf-dev \\"
    echo "       device-tree-compiler gcc-arm-linux-gnueabihf xz-utils cpio kmod dpkg \\"
    echo "       git curl wget rsync unzip file patch"
    exit 1
fi

if [ "$BASE" = buildroot ]; then
    "$ROOT/scripts/build-base.sh" $LEGAL
else
    [ -f "$ROOT/base/initramfs.cpio.gz" ] || {
        echo "base/initramfs.cpio.gz is missing - see base/README.txt"; exit 1; }
    "$ROOT/scripts/build-net.sh"
fi
BASE=$BASE "$ROOT/scripts/build-image.sh"
