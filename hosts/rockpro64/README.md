# Pine64 RockPro64

Headless home server running NixOS from eMMC.

## Hardware

| Part          | Details                                                                  |
| ------------- | ------------------------------------------------------------------------ |
| SoC           | Rockchip RK3399: 2× Cortex-A72 @ 1.8 GHz + 4× Cortex-A53 @ 1.4 GHz        |
| GPU           | Mali-T860 MP4 (unused, headless)                                         |
| RAM           | 2 GB or 4 GB LPDDR4                                                      |
| Boot storage  | **eMMC module** (Pine64 socketed module)                                 |
| Other storage | microSD slot, 16 MiB SPI NOR flash, PCIe 2.0 x4 slot (NVMe via adapter)  |
| Network       | Gigabit Ethernet (RTL8211F PHY)                                          |
| USB           | 2× USB 3.0 (one is Type-C), 2× USB 2.0                                   |
| Power         | 12 V / 3–5 A barrel jack (5.5 × 2.1 mm, centre positive)                 |
| Serial        | UART2 on the Pi-2 header: pin 6 GND, pin 8 TX, pin 10 RX; 3.3 V, 1500000 baud |
| Other         | PWM fan header, RTC battery header                                       |

Device tree: `rockchip/rk3399-rockpro64.dtb` (mainline kernel).

## Boot chain

The RK3399 boot ROM looks for a bootloader in this order:

1. **SPI NOR flash**
2. **eMMC**
3. microSD
4. USB recovery mode (maskrom) if none of the above has one

This config puts U-Boot **on the eMMC** itself, so the eMMC is self-contained.
**The SPI flash must be empty** (or hold a U-Boot that can boot extlinux from
eMMC), because the boot ROM tries SPI first. If the board has ever had firmware
written to SPI (Tow-Boot, an old Armbian/Ayufan U-Boot, etc.), erase it or use the
SPI-disable jumper. The Pine64 wiki documents the jumpers.

On-disk layout of the image (MBR):

| Offset          | Contents                                         |
| --------------- | ------------------------------------------------ |
| sector 64 (32 KiB)    | `idbloader.img` (TPL/SPL: DRAM init)       |
| sector 16384 (8 MiB)  | `u-boot.itb` (U-Boot proper + TF-A BL31)   |
| 16 MiB          | partition 1: FAT `FIRMWARE` (unused on this board) |
| after that      | partition 2: ext4 `NIXOS_SD`, root filesystem with `/boot/extlinux` |

U-Boot reads `/boot/extlinux/extlinux.conf` from the bootable partition, which
lists every NixOS generation. This is where rollbacks are chosen (over serial).
The root partition grows to fill the eMMC on first boot.

## Headless access

- SSH as `jeandudey@rockpro64.local` (mDNS) or the DHCP address from your router.
- If networking doesn't come up: a 3.3 V USB-serial adapter on the pins above,
  `picocom -b 1500000 /dev/ttyUSB0`. Many cheap adapters can't do 1.5 Mbaud;
  CP2102 and FT232 adapters work.

## labgrid access

labgrid has no authentication, so the Tailscale policy decides who can use it.
Tag this machine `tag:labgrid` in the admin console and grant only labgrid's
ports:

| Port                | Service                                                    |
| ------------------- | ---------------------------------------------------------- |
| `tcp:20408`         | Coordinator                                                |
| `tcp:20500-20599`   | Serial ports (`services.labgrid.exporter.portRange`)       |

```jsonc
{
  "groups": {
    "group:lab": ["someone@example.com"],
  },
  "tagOwners": {
    "tag:labgrid": ["autogroup:owner", "autogroup:admin"],
  },
  "grants": [
    // Admins reach everything.
    { "src": ["autogroup:owner", "autogroup:admin"], "dst": ["*"], "ip": ["*"] },
    // Everyone may use the exit nodes.
    { "src": ["autogroup:member"], "dst": ["autogroup:internet"], "ip": ["*"] },
    // Lab users reach labgrid and nothing else on the host.
    { "src": ["group:lab"], "dst": ["tag:labgrid"], "ip": ["tcp:20408", "tcp:20500-20599"] },
  ],
  "tests": [
    {
      "src": "someone@example.com", // a lab user who is not an admin
      "accept": ["tag:labgrid:20408", "tag:labgrid:20500"],
      "deny": ["tag:labgrid:22"],
    },
  ],
}
```

Grants only add access: the default allow-all rule has to be removed for this
to restrict anything. Resources that labgrid drives over SSH (USB power
switches, SD muxes, flashing tools) also need `tcp:22` and an account here.

### Exported boards

| Group               | Board                | Resources                                        |
| ------------------- | -------------------- | ------------------------------------------------ |
| `launchxl-cc1312r1` | TI LAUNCHXL-CC1312R1 | `console` (UART), `aux` (XDS110 data port), `debugger` (JTAG) |

Places are stored by the coordinator, not in this repository. Create one once:

```sh
export LG_COORDINATOR=rockpro64:20408
labgrid-client -p cc1312r1 create
labgrid-client -p cc1312r1 add-match 'rockpro64/launchxl-cc1312r1/*'
labgrid-client -p cc1312r1 acquire
labgrid-client -p cc1312r1 console --name console
```

`debugger` is used over SSH, so the client needs an account here in the
`plugdev` group.

## Updating U-Boot

U-Boot isn't updated by `nixos-rebuild`. The current build is linked at
`/etc/rockpro64/u-boot`. It's rarely necessary, but to rewrite it on the board:

```sh
sudo dd if=/etc/rockpro64/u-boot/idbloader.img of=/dev/mmcblk0 bs=512 seek=64 conv=fsync,notrunc
sudo dd if=/etc/rockpro64/u-boot/u-boot.itb of=/dev/mmcblk0 bs=512 seek=16384 conv=fsync,notrunc
```

Check that `/dev/mmcblk0` is the eMMC first (`lsblk`). Have a serial cable or a
spare SD card at hand: a bad U-Boot means the board won't boot from eMMC.
