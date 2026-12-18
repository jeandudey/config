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

    # U-Boot needs the UART enabled to work, even if nothing is wired to it:
    # with enable_uart=0 it hangs before starting the display (the firmware's
    # rainbow screen stays up). So the mini UART keeps GPIO 14/15 during
    # U-Boot, even with the CaribouLite fitted; Linux frees them (see below).
    # On the Pi 4 this also fixes the core clock so the mini UART baud rate
    # stays stable.
    enable_uart=1

    # Use the GIC interrupt controller, which the mainline kernel expects.
    enable_gic=1
    armstub=armstub8-gic.bin

    # Don't let the firmware draw undervoltage/overtemperature warnings over
    # the kernel's framebuffer. Undervoltage still shows up in dmesg.
    avoid_warnings=1
    disable_overscan=1
    arm_boost=1

    # Don't read a HAT's ID EEPROM (GPIO 0/1) at power-up, so a HAT such as
    # the CaribouLite can't make the firmware apply its overlay or GPIO setup
    # to the device tree U-Boot runs with. Software that needs the EEPROM
    # reads it itself over I2C.
    force_eeprom_read=0

    # Hold the CaribouLite's FPGA in reset from power-up (GPIO 26 is its
    # CRESET_B; CARIBOULITE_FPGA_CRESET in libcariboulite). A held iCE40
    # floats all its I/O, so a bitstream left running across a warm reboot
    # or watchdog reset can't fight U-Boot's UART TX on GPIO 14 (SMI data 6).
    # Linux doesn't claim the pin; libcariboulite releases it and reloads
    # the FPGA when it starts.
    gpio=26=op,dl
  '';

  # A configured HAT FPGA (e.g. the CaribouLite's) keeps driving its pins
  # across a soft reboot, and GPIO 15 (our UART RX) is one of them. Stock
  # U-Boot stops autoboot on any byte, so only the string "stop" may abort it.
  uboot = pkgs.ubootRaspberryPi4_64bit.override {
    extraConfig = ''
      CONFIG_AUTOBOOT_KEYED=y
      CONFIG_AUTOBOOT_STOP_STR="stop"
      CONFIG_AUTOBOOT_PROMPT="Autoboot in %d seconds, type stop to abort\n"
    '';
  };
in
{
  imports = [
    # Builds a raw disk image (MBR: FAT firmware partition + ext4 root) that
    # grows its root partition to fill the microSD card on first boot.
    "${modulesPath}/installer/sd-card/sd-image.nix"
    ../../modules/sd-image-grow-fix.nix
  ];

  nixpkgs.hostPlatform = "aarch64-linux";

  # Mainline kernel, pinned to the 7.3 series. It supports the Pi 4 well and
  # is in the binary cache, unlike the Raspberry Pi vendor kernel.
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_7_3;

  # U-Boot reads /boot/extlinux/extlinux.conf from the root partition and
  # picks broadcom/bcm2711-rpi-4-b.dtb from the kernel's device trees.
  boot.loader.grub.enable = false;
  boot.loader.generic-extlinux-compatible = {
    enable = true;
    # Keep a few generations to roll back to without filling /boot.
    configurationLimit = 10;
  };
  # No boot menu: without it U-Boot boots the default entry without reading
  # serial input, so noise on GPIO 15 can't leave it waiting at a prompt. Roll
  # back from the running system, or by editing DEFAULT in extlinux.conf.
  boot.loader.timeout = 0;

  # Console on HDMI only. GPIO 14/15 (the mini UART, ttyS0) are SMI data lines
  # 6/7 on the CaribouLite, so Linux must not use them as a serial console.
  # U-Boot still prints there; see ./README.md.
  boot.kernelParams = [ "console=tty0" ];

  # Linux sets the pin functions from its own device tree, so turn the mini
  # UART off there and hog GPIO 14/15 as plain inputs (no pull): with the
  # UART disabled the pins would otherwise stay in the UART function U-Boot
  # left them in, with TX actively driven high against the FPGA. An SMI
  # overlay that needs these pins has to replace this hog.
  hardware.deviceTree = {
    filter = "bcm2711-rpi-4-b.dtb";
    overlays = [
      {
        name = "uart1-off-gpio14-15-input";
        dtsText = ''
          /dts-v1/;
          /plugin/;

          / {
            compatible = "brcm,bcm2711";
          };

          &uart1 {
            status = "disabled";
          };

          &gpio {
            pinctrl-names = "default";
            pinctrl-0 = <&gpio14_15_input>;

            gpio14_15_input: gpio14-15-input {
              brcm,pins = <14 15>;
              brcm,function = <0>; /* BCM2835_FSEL_GPIO_IN */
              brcm,pull = <0 0>; /* BCM2835_PUD_OFF */
            };
          };
        '';
      }
    ];
  };

  boot.initrd.availableKernelModules = [
    "sdhci_iproc" # microSD controller (EMMC2)
    "mmc_block"
    "pcie_brcmstb" # PCIe bus the VL805 USB 3 controller sits on
    "reset_raspberrypi" # loads the VL805 firmware so USB works
    "xhci_pci"
    "usb_storage"
    "uas"
  ];

  # Let the BCM2711's hardware watchdog (bcm2835_wdt) reset the board if the
  # system hangs, or if a reboot hangs, since nobody is there to power-cycle it.
  systemd.settings.Manager = {
    RuntimeWatchdogSec = "30s";
    RebootWatchdogSec = "5min";
  };

  # Wi-Fi/Bluetooth firmware for the on-board CYW43455 and similar blobs.
  hardware.enableRedistributableFirmware = true;

  image.baseName = lib.mkForce "nixos-rpi4-${config.system.nixos.label}";

  # `nix build .#nixosConfigurations.rpi4.config.system.build.uboot`, to copy
  # onto an existing card's FAT partition by hand.
  system.build.uboot = uboot;

  sdImage = {
    # FAT partition the Pi's boot ROM/EEPROM reads: GPU firmware, config.txt,
    # U-Boot and the device tree the firmware hands to U-Boot.
    populateFirmwareCommands = ''
      fw=${pkgs.raspberrypifw}/share/raspberrypi/boot
      cp $fw/start4.elf $fw/fixup4.dat $fw/bcm2711-rpi-4-b.dtb firmware/
      cp ${pkgs.raspberrypi-armstubs}/armstub8-gic.bin firmware/
      cp ${uboot}/u-boot.bin firmware/u-boot-rpi4.bin
      cp ${configTxt} firmware/config.txt
    '';

    populateRootCommands = ''
      mkdir -p ./files/boot
      ${config.boot.loader.generic-extlinux-compatible.populateCmd} -c ${config.system.build.toplevel} -d ./files/boot
    '';
  };
}
