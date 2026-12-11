Place the original PICO-8 boot image's initramfs.cpio.gz here.

It is a small Buildroot (2017.11) Linux: BusyBox, glibc, eudev, SDL2 (dispmanx),
ALSA, Raspberry Pi userland, fbcp. The build appends the PicoCalc layer to it;
the file itself is never modified, and its /init is replaced by ours.

Where it comes from (newest first):
  1. "PICO-8 Software" Google Drive folder (Pi Zero 2W build):
     https://drive.google.com/drive/folders/13vjb75Rm_nju97RoVsfpqBvlOvvLAmLt
     from the YouTube video https://youtu.be/SpxgoraozCg
     (that version adds its own /init, gpio_input and 6.18 kernel modules)
  2. PICOPi by Guillermo Amaral:
     https://web.archive.org/web/20160930023349/http://guillermoamaral.com/read/picopi/
     https://web.archive.org/web/20170226230317/http://dl.guillermoamaral.com/picopi/picopi-rpi1.zip
  3. Its build recipe (Buildroot fork, GPL-2.0+), branch "picopi",
     configs/picopi3_defconfig + board/picopi/overlay:
     https://github.com/gamaral/rpi-buildroot/tree/picopi

Expected SHA-256 (the Google Drive version):
4472c083337eed261293d75871dd1a86a69c2ed3bb75e7b5a5a79f3b34f1ace2

Not stored in git: it is a binary build of third-party software, and the
Google Drive version contains additions with no license stated.
