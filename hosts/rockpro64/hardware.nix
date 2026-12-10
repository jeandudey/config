# Board support for the Pine64 RockPro64 (Rockchip RK3399).
# See ./README.md for a description of the hardware and the boot layout.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:

let
  # Stock U-Boot loads its environment from SPI flash (offset 0x3F8000). A
  # stale environment saved there by an older bootloader overrides the load
  # addresses (kernel 0x2080000, initrd 0x6000000), and today's ~70 MB kernel
  # then overlaps the initrd: "RD image overlaps OS image". Never read or
  # write a saved environment; always use the built-in defaults.
  uboot = pkgs.ubootRockPro64.override {
    extraConfig = ''
      # CONFIG_ENV_IS_IN_SPI_FLASH is not set
      CONFIG_ENV_IS_NOWHERE=y
      CONFIG_BOOTDELAY=2
    '';
  };
in
{
  imports = [
    # Builds a raw disk image (MBR: small FAT partition + ext4 root) that
    # grows its root partition to fill the eMMC on first boot.
    "${modulesPath}/installer/sd-card/sd-image.nix"
  ];

  nixpkgs.hostPlatform = "aarch64-linux";

  # U-Boot embeds Rockchip's ARM Trusted Firmware (BL31), which nixpkgs marks
  # "unfree redistributable". Allow only that package.
  nixpkgs.config.allowUnfreePredicate =
    pkg: builtins.elem (lib.getName pkg) [ "arm-trusted-firmware-rk3399" ];

  # The mainline (NixOS default LTS) kernel supports the RK3399 well, so no
  # vendor kernel is needed.
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages;

  # U-Boot reads /boot/extlinux/extlinux.conf from the bootable partition.
  boot.loader.grub.enable = false;
  boot.loader.generic-extlinux-compatible = {
    enable = true;
    # Keep a few generations to roll back to without filling /boot.
    configurationLimit = 10;
  };

  hardware.deviceTree.name = "rockchip/rk3399-rockpro64.dtb";

  # Headless board: the serial console on the Pi-2 header (UART2, 1.5 Mbaud)
  # is the way to debug a boot that never reaches the network.
  boot.kernelParams = [
    "console=tty0"
    "console=ttyS2,1500000n8"
  ];

  boot.initrd.availableKernelModules = [
    "sdhci_of_arasan" # eMMC controller
    "dw_mmc_rockchip" # microSD controller
    "mmc_block"
    "nvme" # NVMe in the PCIe slot
    "pcie_rockchip_host"
    "phy_rockchip_pcie"
    "usb_storage"
    "xhci_plat_hcd"
  ];

  # Firmware blobs (Wi-Fi/BT cards, etc.) that some PCIe/USB add-ons need.
  hardware.enableRedistributableFirmware = true;

  image.baseName = lib.mkForce "nixos-rockpro64-${config.system.nixos.label}";

  sdImage = {
    # U-Boot lives in the gap before the first partition:
    #   idbloader.img at sector 64     (32 KiB)
    #   u-boot.itb    at sector 16384  (8 MiB)
    # The default gap is only 8 MiB, which would collide with u-boot.itb, so
    # start the partitions at 16 MiB instead.
    firmwarePartitionOffset = 16;

    # The FAT "firmware" partition only matters on Raspberry Pis. Nothing
    # needs to go in it here.
    populateFirmwareCommands = "";

    populateRootCommands = ''
      mkdir -p ./files/boot
      ${config.boot.loader.generic-extlinux-compatible.populateCmd} -c ${config.system.build.toplevel} -d ./files/boot
    '';

    postBuildCommands = ''
      dd if=${uboot}/idbloader.img of=$img conv=fsync,notrunc bs=512 seek=64
      dd if=${uboot}/u-boot.itb    of=$img conv=fsync,notrunc bs=512 seek=16384
    '';
  };

  # nixpkgs' first-boot grow script reads the partition number from
  # `lsblk -o MAJ:MIN`, which util-linux 2.42 pads with spaces ("179:2  "),
  # so sfdisk fails with "failed to parse partition number: '2  '" and the
  # root filesystem stays at its 3.5 GiB image size. Same script, with the
  # whitespace stripped. Drop this once nixpkgs fixes it upstream.
  systemd.services.expand-root-partition.script = lib.mkForce ''
    set -e
    rootPart=$(${pkgs.util-linux}/bin/findmnt -n -o SOURCE /)
    bootDevice=$(${pkgs.util-linux}/bin/lsblk -npo PKNAME "$rootPart" | tr -d '[:space:]')
    partNum=$(${pkgs.util-linux}/bin/lsblk -npo MAJ:MIN "$rootPart" | ${pkgs.gawk}/bin/awk -F: '{print $2}' | tr -d '[:space:]')

    echo ",+," | ${pkgs.util-linux}/bin/sfdisk -N"$partNum" --no-reread "$bootDevice"
    ${pkgs.util-linux}/bin/partx -u "$bootDevice"
    ${pkgs.e2fsprogs}/bin/resize2fs "$rootPart"
  '';

  # Keep the U-Boot build reachable from the system so it can be rewritten to
  # the eMMC later if needed (see README.md, "Updating U-Boot").
  environment.etc."rockpro64/u-boot".source = uboot;
}
