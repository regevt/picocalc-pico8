#!/bin/bash
# Builds the PicoCalc boot image and SD card folder.
#
# Everything third-party is downloaded here, pinned to exact versions:
#   - Raspberry Pi kernel/firmware snapshot (rpi-firmware)      -> work/rpi-firmware
#   - matching kernel source (to compile the keyboard driver)   -> work/linux
#   - PicoCalc keyboard driver + LCD init (ironat/picocalc_trixie) -> work/picocalc_trixie
#   - Wi-Fi chip firmware + regulatory DB (.deb packages)       -> work/debs
# Output: out/sdcard/
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
B="$ROOT/work"
OUT="$ROOT/out"
STAGE="$OUT/rootfs-layer"          # files that go into the extra initramfs layer
SD="$OUT/sdcard"

KVER=6.18.34-v7+
FW_COMMIT=5619325dbe16                                  # rpi-firmware "kernel: Bump to 6.18.34"
LINUX_COMMIT=c8c7494100e99ee05b11aaa4f0588a223a63d1af   # from that commit's git_hash file
TRIXIE_COMMIT=205921d96054d650a113788df3b1d61e028f5612  # ironat/picocalc_trixie
BASE_SHA256=4472c083337eed261293d75871dd1a86a69c2ed3bb75e7b5a5a79f3b34f1ace2
FWD=firmware-brcm80211_20260519-1~bpo13+1+rpt4_all.deb
FWD_SHA=45fd359a0783d476eaeb863ffeed6ba4cc701d77a8aea9afeaab7517cc6f42f0
RDB=wireless-regdb_2026.09.03-1~deb13u1_all.deb
RDB_SHA=a38e446ad81bc015c15d99e17af6c76ad1bafe507d2f28b869cbbbba86f94d55

export ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf-
step() { printf '\n==> [image] %s\n' "$*"; }
mkdir -p "$B"

# Which base root filesystem to put under the PicoCalc layer:
#   BASE=buildroot (default)  built from source by scripts/build-base.sh
#   BASE=drive                the original PICO-8 image's initramfs in base/
BASE="${BASE:-buildroot}"

# ---------------------------------------------------------------------------
step "Check base image ($BASE)"
case "$BASE" in
  buildroot)
    BASE_CPIO="$B/br-out/images/rootfs.cpio.gz"
    [ -f "$BASE_CPIO" ] || { echo "missing $BASE_CPIO - run scripts/build-base.sh"; exit 1; } ;;
  drive)
    BASE_CPIO="$ROOT/base/initramfs.cpio.gz"
    echo "$BASE_SHA256  $BASE_CPIO" | sha256sum -c --quiet \
      || echo "   WARNING: base/initramfs.cpio.gz differs from the one this was built for" ;;
  *) echo "BASE must be 'buildroot' or 'drive'"; exit 1 ;;
esac

# ---------------------------------------------------------------------------
step "Raspberry Pi firmware snapshot $FW_COMMIT (sparse: only what we need)"
FW="$B/rpi-firmware"
if [ ! -d "$FW/.git" ]; then
    git init -q "$FW"
    git -C "$FW" remote add origin https://github.com/raspberrypi/rpi-firmware
    git -C "$FW" fetch -q --depth 1 --filter=blob:none origin \
        "$(curl -s https://api.github.com/repos/raspberrypi/rpi-firmware/commits/$FW_COMMIT \
           | python3 -c 'import json,sys;print(json.load(sys.stdin)["sha"])')"
fi
git -C "$FW" sparse-checkout set --no-cone "/modules/$KVER/" /overlays/ /Module7.symvers \
    /bootcode.bin /start.elf /fixup.dat /kernel7.img /bcm2710-rpi-zero-2-w.dtb
git -C "$FW" checkout -q FETCH_HEAD 2>/dev/null || git -C "$FW" checkout -q HEAD

# ---------------------------------------------------------------------------
step "Kernel source $LINUX_COMMIT"
LINUX="$B/linux"
if [ ! -f "$LINUX/Makefile" ]; then
    git init -q "$LINUX"
    git -C "$LINUX" remote add origin https://github.com/raspberrypi/linux
    git -C "$LINUX" fetch -q --depth 1 origin "$LINUX_COMMIT"
    git -C "$LINUX" checkout -q FETCH_HEAD
fi
if [ ! -f "$LINUX/include/generated/utsrelease.h" ]; then
    make -C "$LINUX" -s bcm2709_defconfig                 # same config RPi's buildbot uses
    cp "$FW/Module7.symvers" "$LINUX/Module.symvers"      # symbol CRCs of the real kernel
    make -C "$LINUX" -s -j"$(nproc)" modules_prepare
fi
[ "$(make -C "$LINUX" -s kernelrelease)" = "$KVER" ] || { echo "kernel version mismatch"; exit 1; }

# ---------------------------------------------------------------------------
step "PicoCalc keyboard driver + LCD init (picocalc_trixie @ ${TRIXIE_COMMIT:0:7})"
TRX="$B/picocalc_trixie"
if [ ! -d "$TRX/.git" ]; then
    git init -q "$TRX"
    git -C "$TRX" remote add origin https://github.com/ironat/picocalc_trixie
    git -C "$TRX" fetch -q --depth 1 origin "$TRIXIE_COMMIT"
    git -C "$TRX" checkout -q FETCH_HEAD
fi
KBD="$B/kbd"; rm -rf "$KBD"; cp -r "$TRX/picocalc_kbd" "$KBD"
make -C "$LINUX" M="$KBD" -s modules 2>&1 | grep -vE "warning:|^\s|^$|In function|At top level" || true
dtc -@ -I dts -O dtb -o "$KBD/picocalc_kbd.dtbo" "$KBD/dts/picocalc_kbd-overlay.dts" 2>/dev/null

# ---------------------------------------------------------------------------
step "Wi-Fi firmware + regulatory database packages"
DEBS="$B/debs"; mkdir -p "$DEBS"
[ -f "$DEBS/$FWD" ] || curl -sfL -o "$DEBS/$FWD" "http://archive.raspberrypi.com/debian/pool/main/f/firmware-nonfree/$FWD"
[ -f "$DEBS/$RDB" ] || curl -sfL -o "$DEBS/$RDB" "http://deb.debian.org/debian/pool/main/w/wireless-regdb/$RDB"
( cd "$DEBS" && printf '%s  %s\n' "$FWD_SHA" "$FWD" "$RDB_SHA" "$RDB" | sha256sum -c --quiet )
rm -rf "$DEBS/x"; mkdir "$DEBS/x"
dpkg-deb -x "$DEBS/$FWD" "$DEBS/x"; dpkg-deb -x "$DEBS/$RDB" "$DEBS/x"

# ---------------------------------------------------------------------------
step "Stage the initramfs layer"
rm -rf "$OUT"; mkdir -p "$STAGE" "$SD/overlays"
MOD="$STAGE/lib/modules/$KVER"; mkdir -p "$MOD/extra"

# Modules /init loads; dependencies are pulled in recursively from modules.dep.
WANT="uinput snd-bcm2835 i2c-bcm2835 i2c-dev spi-bcm2835 gpio_backlight panel-mipi-dbi
      brcmfmac brcmfmac-cyw brcmfmac-wcc"
DEP="$FW/modules/$KVER/modules.dep"
declare -A seen=()
add_mod() {   # $1 = path relative to modules dir, e.g. kernel/drivers/.../x.ko.xz
    [ -n "${seen[$1]:-}" ] && return; seen[$1]=1
    local line; line=$(grep "^$1:" "$DEP")
    for d in ${line#*:}; do add_mod "$d"; done
    mkdir -p "$MOD/$(dirname "$1")"
    xz -dc "$FW/modules/$KVER/$1" > "$MOD/${1%.xz}"      # busybox modprobe can't load .ko.xz
}
for m in $WANT; do
    p=$(grep -oE "^[^:]*/${m//-/[-_]}\.ko\.xz:" "$DEP" | tr -d :)
    [ -n "$p" ] || { echo "module $m not found"; exit 1; }
    add_mod "$p"
done
cp "$KBD/picocalc_kbd.ko" "$MOD/extra/"
cp "$FW/modules/$KVER"/modules.{order,builtin,builtin.modinfo} "$MOD/"
depmod -b "$STAGE" "$KVER"          # writes modules.dep (+alias etc.) for just these files
echo "   kernel modules: $(find "$MOD" -name '*.ko' | wc -l)"

# Our own files: /init, wifi script, wget wrapper, udev/alsa config
cp -r "$ROOT/rootfs/." "$STAGE/"
chmod 755 "$STAGE/init" "$STAGE"/sbin/picocalc-wifi{,-menu} "$STAGE/usr/bin/wget" "$STAGE/www/cgi-bin/carts"

# LCD init sequence for panel-mipi-dbi
mkdir -p "$STAGE/lib/firmware/brcm"
cp "$TRX/picomipi.bin" "$STAGE/lib/firmware/"

# Wi-Fi chip firmware (all Zero 2W chip revisions) + signed regulatory database
for f in "$DEBS"/x/usr/lib/firmware/brcm/brcmfmac434{30,30b0,36,36s}-sdio.*; do
    case "$f" in *raspberrypi,model-zero-2-w*|*-sdio.bin|*-sdio.txt|*-sdio.clm_blob)
        cp -L "$f" "$STAGE/lib/firmware/brcm/" ;; esac      # -L: copy symlink targets
done
cp "$DEBS/x/usr/lib/firmware/regulatory.db-upstream"     "$STAGE/lib/firmware/regulatory.db"
cp "$DEBS/x/usr/lib/firmware/regulatory.db.p7s-upstream" "$STAGE/lib/firmware/regulatory.db.p7s"

# Network tools: the Buildroot base has wpa_supplicant, curl and CA certs built in.
# The old Drive base has none, so add the static ones from build-net.sh.
if [ "$BASE" = drive ]; then
    NET="$B/net-bin"
    mkdir -p "$STAGE/usr/sbin" "$STAGE/etc/ssl/certs"
    cp "$NET"/{wpa_supplicant,wpa_cli} "$STAGE/usr/sbin/"
    cp "$NET/curl" "$STAGE/usr/bin/"
    cp "$NET/cacert.pem" "$STAGE/etc/ssl/certs/ca-certificates.crt"
fi

# ---------------------------------------------------------------------------
step "Build initramfs = base + PicoCalc layer (concatenated)"
# The kernel unpacks concatenated cpio archives in order; later files win.
( cd "$STAGE" && find . | LC_ALL=C sort | cpio -o -H newc -R 0:0 --quiet | gzip -9 ) \
    > "$OUT/picocalc-layer.cpio.gz"
cat "$BASE_CPIO" "$OUT/picocalc-layer.cpio.gz" > "$SD/initramfs.cpio.gz"

# ---------------------------------------------------------------------------
step "Assemble SD card folder"
cp "$FW"/{bootcode.bin,start.elf,fixup.dat,kernel7.img,bcm2710-rpi-zero-2-w.dtb} "$SD/"
cp "$ROOT/boot/config.txt" "$ROOT/boot/cmdline.txt" "$ROOT/boot/wifi.txt.example" "$SD/"
for o in mipi-dbi-spi audremap disable-bt; do cp "$FW/overlays/$o.dtbo" "$SD/overlays/"; done
cp "$FW/overlays/overlay_map.dtb" "$SD/overlays/"
cp "$KBD/picocalc_kbd.dtbo" "$SD/overlays/"
cp -r "$ROOT/pico-8" "$SD/"
[ -f "$ROOT/pico-8/pico8_dyn" ] || echo "   NOTE: no PICO-8 in pico-8/ - copy your PICO-8 for Raspberry Pi files there (or onto the card)"

step "Done -> $SD"
ls -la "$SD"
