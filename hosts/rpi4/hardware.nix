# Board support for the Raspberry Pi 4 Model B (Broadcom BCM2711), booting
# from microSD. See ./README.md for the boot chain and the card layout.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:

let
  # Read by the GPU firmware (start4.elf) before any ARM core runs.
  configTxt = pkgs.writeText "config.txt" ''
    # Chain-load U-Boot, which then reads /boot/extlinux/extlinux.conf.
    kernel=u-boot-rpi4.bin
    arm_64bit=1

    # U-Boot needs the UART enabled to work, even if nothing is wired to it.
    # On the Pi 4 this also fixes the core clock so the mini UART baud rate
    # (ttyS0 on GPIO 14/15) stays stable.
    enable_uart=1

    # Use the GIC interrupt controller, which the mainline kernel expects.
    enable_gic=1
    armstub=armstub8-gic.bin

    # Don't let the firmware draw undervoltage/overtemperature warnings over
    # the kernel's framebuffer. Undervoltage still shows up in dmesg.
    avoid_warnings=1
    disable_overscan=1
    arm_boost=1
  '';
in
{
  imports = [
    # Builds a raw disk image (MBR: FAT firmware partition + ext4 root) that
    # grows its root partition to fill the microSD card on first boot.
    "${modulesPath}/installer/sd-card/sd-image.nix"
    ../../modules/sd-image-grow-fix.nix
  ];

  nixpkgs.hostPlatform = "aarch64-linux";

  # The mainline (NixOS default LTS) kernel supports the Pi 4 well and is in
  # the binary cache, unlike the Raspberry Pi vendor kernel.
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages;

  # U-Boot reads /boot/extlinux/extlinux.conf from the root partition and
  # picks broadcom/bcm2711-rpi-4-b.dtb from the kernel's device trees.
  boot.loader.grub.enable = false;
  boot.loader.generic-extlinux-compatible = {
    enable = true;
    # Keep a few generations to roll back to without filling /boot.
    configurationLimit = 10;
  };

  # Serial console on GPIO 14 (TX, pin 8) / GPIO 15 (RX, pin 10), 115200 baud.
  boot.kernelParams = [
    "console=tty0"
    "console=ttyS0,115200n8"
  ];

  boot.initrd.availableKernelModules = [
    "sdhci_iproc" # microSD controller (EMMC2)
    "mmc_block"
    "pcie_brcmstb" # PCIe bus the VL805 USB 3 controller sits on
    "reset_raspberrypi" # loads the VL805 firmware so USB works
    "xhci_pci"
    "usb_storage"
    "uas"
  ];

  # Wi-Fi/Bluetooth firmware for the on-board CYW43455 and similar blobs.
  hardware.enableRedistributableFirmware = true;

  image.baseName = lib.mkForce "nixos-rpi4-${config.system.nixos.label}";

  sdImage = {
    # FAT partition the Pi's boot ROM/EEPROM reads: GPU firmware, config.txt,
    # U-Boot and the device tree the firmware hands to U-Boot.
    populateFirmwareCommands = ''
      fw=${pkgs.raspberrypifw}/share/raspberrypi/boot
      cp $fw/start4.elf $fw/fixup4.dat $fw/bcm2711-rpi-4-b.dtb firmware/
      cp ${pkgs.raspberrypi-armstubs}/armstub8-gic.bin firmware/
      cp ${pkgs.ubootRaspberryPi4_64bit}/u-boot.bin firmware/u-boot-rpi4.bin
      cp ${configTxt} firmware/config.txt
    '';

    populateRootCommands = ''
      mkdir -p ./files/boot
      ${config.boot.loader.generic-extlinux-compatible.populateCmd} -c ${config.system.build.toplevel} -d ./files/boot
    '';
  };
}
