# PICO-8 on PicoCalc (Raspberry Pi Zero 2W)

A tiny Linux that boots straight into PICO-8 on a ClockworkPi PicoCalc with a Pi Zero 2W:

Based on [PICOPi](https://web.archive.org/web/20160930023349/http://guillermoamaral.com/read/picopi/)
by Guillermo Amaral (via a [Pi Zero 2W version](https://youtu.be/SpxgoraozCg)), with drivers taken from
[ironat/picocalc_trixie](https://github.com/ironat/picocalc_trixie).

## Quick start
```bash
./build-all.sh
```
 Ubuntu/Debian:
```bash
sudo apt-get install -y gcc g++ make flex bison bc libssl-dev libelf-dev device-tree-compiler gcc-arm-linux-gnueabihf xz-utils cpio kmod dpkg git curl wget rsync unzip file patch
```
Then copy everything in `out/sdcard/` to a FAT32 SD card, put your PICO-8 for Raspberry Pi
files in its `pico-8/` folder (or in `pico-8/` here before building), `sync`, eject, boot.

| Command | Does |
|---|---|
| `./build-all.sh` | build; base system compiled from source with Buildroot |
| `./build-all.sh legal-info` | also collect licenses + sources of every package (`work/br-out/legal-info/`) |
| `./build-all.sh --drive-base` | instead use the original image's base (`base/initramfs.cpio.gz`, see `base/README.txt`) |
| `./build-all.sh clean` | wipe `work/` and `out/` first |

## Wi-Fi
Press **W** when "Press W for Wi-Fi setup" appears during startup (the battery level is shown there too). Choose a network, type its
password (left Shift for capitals) and it's saved to `wifi.txt` on the card. You can save
several; the one in range is used. You can also write `wifi.txt` on a PC, see
`wifi.txt.example`. Passwords are stored as plain text. If it doesn't connect, read
`picocalc-wifi.log` on the card.

## Uploading carts
With the PicoCalc on Wi-Fi, open <http://picocalc.local> on a computer or phone on the same
network and choose `.p8`, `.p8.png`, `.p8.rom` or `.lua` files. They go to `pico-8/carts`.
If that name doesn't open, run the `upload-carts` cart on the PicoCalc: it shows the IP address
to use instead.

There is no password: anyone on the same network can add or replace carts (nothing else on the
card). Put `upload=off` in `wifi.txt` to turn the page off. Not available with `--drive-base`.

## Layout
| Path | What | In git |
|---|---|---|
| `build-all.sh` | one command: checks tools, runs the scripts below | yes |
| `scripts/build-base.sh` | builds the base root filesystem with Buildroot | yes |
| `scripts/build-image.sh` | fetches kernel/firmware/drivers, adds the PicoCalc layer, assembles the SD folder | yes |
| `scripts/build-net.sh` | static wpa_supplicant + curl, only for `--drive-base` | yes |
| `buildroot/` | Buildroot external tree: `configs/picocalc_defconfig`, packages `rpi-userland-legacy`, `rpi-fbcp`, post-build script | yes |
| `boot/` | `config.txt`, `cmdline.txt`, `wifi.txt.example` → card root | yes |
| `rootfs/` | PicoCalc layer files (`/init`, Wi-Fi scripts and menu, upload page in `www/`, `wget` wrapper, configs) | yes |
| `base/` | original `initramfs.cpio.gz` (optional) | no (placeholder only) |
| `pico-8/` | PICO-8 files | no (placeholder only) |
| `work/` | downloads + compile cache, safe to delete | no |
| `out/sdcard/` | result | no |

## Changing things
| Change | Edit | Rebuild? | Copy to card |
|---|---|---|---|
| boot sequence, drivers loaded | `rootfs/init` | yes | `initramfs.cpio.gz` |
| Wi-Fi startup | `rootfs/sbin/picocalc-wifi`, `rootfs/usr/lib/picocalc/wifi.sh` | yes | `initramfs.cpio.gz` |
| Wi-Fi menu | `rootfs/sbin/picocalc-wifi-menu` | yes | `initramfs.cpio.gz` |
| upload page | `rootfs/www/` | yes | `initramfs.cpio.gz` |
| packages in the base system | `buildroot/configs/picocalc_defconfig` | yes | `initramfs.cpio.gz` |
| screen/overlays/firmware options | `boot/config.txt` | no | `config.txt` |
| kernel command line | `boot/cmdline.txt` | no | `cmdline.txt` |
| Wi-Fi network | boot menu (W), or `wifi.txt` on the card | no | – |

To browse Buildroot options interactively:
`make -C work/br-out menuconfig`, then `make -C work/br-out savedefconfig BR2_DEFCONFIG=$PWD/buildroot/configs/picocalc_defconfig`.


## Licensing
This repository contains only original build scripts, configs and Buildroot package recipes
(the two restored recipes are GPL-2.0+ like the rest of Buildroot). Everything else is
downloaded by the build from its official source, or supplied by you:

| Component | License | How handled |
|---|---|---|
| PICO-8 | proprietary (Lexaloffle) | not in repo – you supply it |
| Base system packages | various open source; `./build-all.sh legal-info` lists each license and collects all sources | built from source by Buildroot |
| Linux kernel + modules | GPL-2.0 | downloaded (rpi-firmware, raspberrypi/linux) |
| Pi boot firmware (`start.elf`, …) | Broadcom redistributable binary licence | downloaded |
| Wi-Fi chip firmware | Cypress/Broadcom redistributable binary licence | downloaded (`firmware-brcm80211`) |
| `regulatory.db` | ISC | downloaded (`wireless-regdb`) |
| `picocalc_kbd` driver | GPL-2.0-only (SPDX header) | downloaded (picocalc_trixie, pinned) |
| `picomipi.bin` LCD init | no license stated | downloaded (picocalc_trixie, pinned) |
| optional `--drive-base` input | see `base/README.txt` | not in repo – you supply it |