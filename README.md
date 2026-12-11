# PICO-8 on PicoCalc (Raspberry Pi Zero 2W)

A tiny Linux that boots straight into PICO-8 on a ClockworkPi PicoCalc with a Pi Zero 2W:
SPI LCD, I2C keyboard, PWM audio, Wi-Fi with online Splore, and power-off on exit.
Based on [PICOPi](https://web.archive.org/web/20160930023349/http://guillermoamaral.com/read/picopi/)
by Guillermo Amaral (via a [Pi Zero 2W version](https://youtu.be/SpxgoraozCg)), with drivers taken from
[ironat/picocalc_trixie](https://github.com/ironat/picocalc_trixie).

## Quick start
```bash
./build-all.sh        # first run: ~45 min, downloads ~3 GB; later runs: seconds to minutes
```
Needs (Ubuntu/Debian):
```bash
sudo apt-get install -y gcc g++ make flex bison bc libssl-dev libelf-dev device-tree-compiler gcc-arm-linux-gnueabihf xz-utils cpio kmod dpkg git curl wget rsync unzip file patch
```
Then copy everything in `out/sdcard/` to a FAT32 SD card, put your PICO-8 for Raspberry Pi
files in its `pico-8/` folder (or in `pico-8/` here before building), add a `wifi.txt`
(see `wifi.txt.example`), `sync`, eject, boot.

| Command | Does |
|---|---|
| `./build-all.sh` | build; base system compiled from source with Buildroot |
| `./build-all.sh legal-info` | also collect licenses + sources of every package (`build/br-out/legal-info/`) |
| `./build-all.sh --drive-base` | instead use the original image's base (`base/initramfs.cpio.gz`, see `base/README.txt`) |
| `./build-all.sh clean` | wipe `build/` and `out/` first |

## Layout
| Path | What | In git |
|---|---|---|
| `build-all.sh` | one command: checks tools, runs the scripts below | yes |
| `scripts/build-base.sh` | builds the base root filesystem with Buildroot | yes |
| `scripts/build-image.sh` | fetches kernel/firmware/drivers, adds the PicoCalc layer, assembles the SD folder | yes |
| `scripts/build-net.sh` | static wpa_supplicant + curl, only for `--drive-base` | yes |
| `buildroot/` | Buildroot external tree: `configs/picocalc_defconfig`, packages `rpi-userland-legacy`, `rpi-fbcp`, post-build script | yes |
| `boot/` | `config.txt`, `cmdline.txt`, `wifi.txt.example` → card root | yes |
| `rootfs/` | PicoCalc layer files (`/init`, Wi-Fi script, `wget` wrapper, configs) | yes |
| `base/` | original `initramfs.cpio.gz` (optional) | no (placeholder only) |
| `pico-8/` | PICO-8 files | no (placeholder only) |
| `build/` | downloads + compile cache, safe to delete | no |
| `out/sdcard/` | result | no |

## Changing things
| Change | Edit | Rebuild? | Copy to card |
|---|---|---|---|
| boot sequence, drivers loaded | `rootfs/init` | yes | `initramfs.cpio.gz` |
| Wi-Fi startup | `rootfs/sbin/picocalc-wifi` | yes | `initramfs.cpio.gz` |
| packages in the base system | `buildroot/configs/picocalc_defconfig` | yes | `initramfs.cpio.gz` |
| screen/overlays/firmware options | `boot/config.txt` | no | `config.txt` |
| kernel command line | `boot/cmdline.txt` | no | `cmdline.txt` |
| Wi-Fi network | `wifi.txt` on the card | no | – |

To browse Buildroot options interactively:
`make -C build/br-out menuconfig`, then `make -C build/br-out savedefconfig BR2_DEFCONFIG=$PWD/buildroot/configs/picocalc_defconfig`.

## How it works
**Boot:** Pi firmware → `config.txt` → 32-bit kernel `6.18.34-v7+` + `initramfs.cpio.gz`
(runs entirely from RAM) → `/init`.

**initramfs = base + layer.** The kernel unpacks concatenated cpio archives in order,
later files winning.
- *Base*: a small Buildroot system — BusyBox, glibc, eudev, ALSA, SDL2 with its dispmanx
  ("RPI") video driver, Raspberry Pi userland (GPU libraries), `fbcp`, wpa_supplicant, curl,
  CA certificates. It is a port of PicoPi's `picopi3_defconfig` to Buildroot 2026.02 LTS.
  Buildroot dropped `rpi-userland` in Dec 2025, so `buildroot/package/rpi-userland-legacy`
  carries its last version, and `buildroot/external.mk` re-enables SDL2's dispmanx driver.
- *PicoCalc layer*: our `rootfs/` + kernel modules + LCD init + Wi-Fi firmware.

**`/init`:** mounts `/dev /proc /sys`, starts udev, loads modules (I2C, SPI, LCD panel,
keyboard, audio), waits for `/dev/fb1` and starts `fbcp`, mounts the SD card, starts Wi-Fi
in the background, runs `pico-8/pico8_dyn -splore`; when PICO-8 exits it syncs, unmounts and
asks the keyboard MCU (I2C 0x1f, reg 0x8e) to cut power.

| Part | How |
|---|---|
| Display | PICO-8 → SDL2 (dispmanx) → virtual 320×320 HDMI → `fbcp` copies → `/dev/fb1` (`panel-mipi-dbi`, SPI0, init from `picomipi.bin`). `fbcon=map:1` makes the console set a mode on fb1, which powers the panel + backlight on. |
| Keyboard | `picocalc_kbd.ko` polls the keyboard MCU over I2C1 @ 0x1f, reports Linux key events. **Right Shift toggles mouse mode.** |
| Audio | `snd-bcm2835` "Headphones" output, PWM remapped to GPIO 12/13 (`audremap`). HDMI audio disabled; `/etc/asound.conf` selects the card by name. |
| Wi-Fi | `brcmfmac` + chip firmware → `wpa_supplicant` (WPA2/WPA3) → `udhcpc` → clock from HTTP `Date:` header → HTTPS check. Log: `picocalc-wifi.log` on the card. |
| BBS downloads | `use_wget 1` in `pico-8/config.txt` (set by init); `/usr/bin/wget` is a wrapper around `curl` (BusyBox wget has no HTTPS). |

The keyboard module must match the kernel exactly, so the build uses the exact kernel source
commit (`git_hash` in rpi-firmware), Raspberry Pi's `bcm2709_defconfig` and the real
`Module7.symvers`.

## Debugging
Logs written to the SD card each boot:
- `picocalc-boot.log` – kernel log right after the SD card mounts
- `picocalc-boot2.log` – 15 s later: processes, framebuffers, sound cards, full kernel log
- `picocalc-wifi.log` – each Wi-Fi step (no password)

Serial console: 3.3 V USB-UART on GPIO14/15, 115200 baud.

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

To publish ready-made SD images: build with `legal-info`, ship its license texts and sources
(or a written offer) alongside, include the firmware licences, and leave PICO-8 out. The one
open question is `picomipi.bin` (no license stated by picocalc_trixie).
