#!/bin/bash
# Builds the base root filesystem from source with Buildroot.
# Recipe: buildroot/configs/picocalc_defconfig (port of PicoPi's picopi3_defconfig)
# Output: work/br-out/images/rootfs.cpio.gz
#         work/br-out/legal-info/  (licenses + sources, with ./build-all.sh legal-info)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
B="$ROOT/work"
BR_VERSION=2026.02.3                     # LTS release
BR_SHA256=5a59e7501b0b4ec52c41f4bfa79412320e0b37eae5f719605a258e8d0c6fc7fb
BR="$B/buildroot-$BR_VERSION"
O="$B/br-out"                            # Buildroot output dir (keeps its source tree clean)
DEFCONFIG="$ROOT/buildroot/configs/picocalc_defconfig"

step() { printf '\n==> [base] %s\n' "$*"; }
mkdir -p "$B"

step "Buildroot $BR_VERSION"
if [ ! -d "$BR" ]; then
    [ -f "$BR.tar.xz" ] || curl -sfL -o "$BR.tar.xz" "https://buildroot.org/downloads/buildroot-$BR_VERSION.tar.xz"
    echo "$BR_SHA256  $BR.tar.xz" | sha256sum -c --quiet
    tar xf "$BR.tar.xz" -C "$B"
fi

# (Re)load the config when it's new or the defconfig changed
if [ ! -f "$O/.config" ] || [ "$DEFCONFIG" -nt "$O/.config" ]; then
    step "Load picocalc_defconfig"
    make -s -C "$BR" O="$O" BR2_EXTERNAL="$ROOT/buildroot" picocalc_defconfig
fi

# Buildroot doesn't notice changes to the BusyBox options, so rebuild it ourselves
FRAGMENT="$ROOT/buildroot/board/busybox.fragment"
for stamp in "$O"/build/busybox-*/.stamp_configured; do
    if [ -f "$stamp" ] && [ "$FRAGMENT" -nt "$stamp" ]; then
        step "BusyBox options changed: rebuild it"
        make -s -C "$O" busybox-dirclean
    fi
done

step "Build (first run: downloads all sources, ~20-40 min; later runs: only what changed)"
LOG="$B/br-build.log"
if ! make -C "$O" > "$LOG" 2>&1; then
    echo "Buildroot build failed - last lines of $LOG:"; tail -40 "$LOG"; exit 1
fi

if [ "${1:-}" = legal-info ]; then
    step "Collect licenses + sources (make legal-info)"
    make -C "$O" legal-info >> "$LOG" 2>&1
    echo "   -> $O/legal-info"
fi
ls -la "$O/images/rootfs.cpio.gz"
