# Raspberry Pi 4 Model B

Headless machine running NixOS from a microSD card.

## Hardware

| Part         | Details                                                             |
| ------------ | ------------------------------------------------------------------- |
| SoC          | Broadcom BCM2711: 4× Cortex-A72 @ 1.5–1.8 GHz                        |
| RAM          | 1, 2, 4 or 8 GB LPDDR4                                              |
| Boot storage | **microSD**                                                         |
| Network      | Gigabit Ethernet (`end0`), Wi-Fi 5 + Bluetooth 5.0 (CYW43455)       |
| USB          | 2× USB 3.0 (VL805 on PCIe), 2× USB 2.0                              |
| Power        | 5 V / 3 A USB-C (undervoltage causes random crashes and SD corruption) |
| Serial       | Mini UART on GPIO 14/15: pin 6 GND, pin 8 TX, pin 10 RX; 3.3 V, 115200 baud (U-Boot only) |

Device tree: `broadcom/bcm2711-rpi-4-b.dtb` (mainline kernel).

## Boot chain

1. The boot ROM runs the **SPI EEPROM** bootloader (on the board, not the card).
   Its default boot order tries the microSD card first.
2. The EEPROM loads `start4.elf` and `fixup4.dat` from the card's FAT partition;
   the GPU firmware reads `config.txt`.
3. The firmware loads `armstub8-gic.bin` and `u-boot-rpi4.bin` and starts it.
4. U-Boot reads `/boot/extlinux/extlinux.conf` from the root partition, which
   lists every NixOS generation, and boots the default one at once.

There's no boot menu, and U-Boot's autoboot only stops when you type `stop` on the
serial console, so stray bytes on the UART RX pin (say from a HAT that shares
GPIO 15) can't hold up the boot. To boot an older generation, set `DEFAULT` in
`/boot/extlinux/extlinux.conf` (e.g. `nixos-42`), or from the U-Boot prompt run
`sysboot -p mmc 0:2 any ${scriptaddr} /boot/extlinux/extlinux.conf` to get the menu.

Card layout (MBR):

| Partition | Contents                                                         |
| --------- | ---------------------------------------------------------------- |
| 1: FAT `FIRMWARE` | GPU firmware, `config.txt`, armstub, U-Boot, firmware DTB |
| 2: ext4 `NIXOS_SD` | Root filesystem with `/boot/extlinux`; grows to fill the card on first boot |

The FAT partition isn't mounted and isn't touched by deploys. If a nixpkgs update
ever needs newer firmware or U-Boot, reflash the card or copy the files over by hand
(`sudo mkdir -p /mnt && sudo mount /dev/disk/by-label/FIRMWARE /mnt`; NixOS has no
`/mnt` by default).

If the board won't boot from the card at all, the EEPROM may be old or set to a
different boot order: flash the "Bootloader → SD card boot" image from Raspberry Pi
Imager onto a spare card, boot it once, and then use the NixOS card again.

## Headless access

- SSH as `jeandudey@rpi4.local` (mDNS) or the DHCP address from your router.
  Add a `Host rpi4` entry to `~/.ssh/config` (like the `rockpro64` one) for Colmena.
- If networking doesn't come up: HDMI and a USB keyboard. Linux has no serial
  console: GPIO 14/15 are SMI data lines on the CaribouLite HAT, so the kernel's
  device tree turns the mini UART off and holds both pins as inputs. U-Boot still
  prints on the UART, so a 3.3 V USB-serial adapter on the pins above
  (`picocom -b 115200 /dev/ttyUSB0`) shows the boot up to the kernel starting,
  and lets you type `stop` to get the U-Boot prompt.

## microSD wear

Cards wear out under constant writes. The journal is capped at 200 MB and swap is
zram (RAM), not on the card. Use an A1/A2-rated card from a known brand.
