#!/bin/sh
# Runs after all packages are installed, before the rootfs is packed.
# $1 = target directory
set -e
TARGET="$1"

# GDB pretty-printer scripts copied from the toolchain: useless on the device,
# and they contain absolute paths of the build machine.
find "$TARGET/usr/lib" "$TARGET/lib" -name '*-gdb.py' -delete 2>/dev/null || true

# mdnsd installs an example that advertises SSH, which this system doesn't have.
rm -f "$TARGET/etc/mdns.d/ssh.service"
