# System configuration for the RockPro64 (headless, managed over SSH).
{ ... }:

{
  imports = [
    ./hardware.nix
    ../../modules/base.nix
    ../../modules/labgrid.nix
    ../../modules/tailscale-exit-node.nix
  ];

  networking.hostName = "rockpro64";

  # labgrid lab host: the coordinator and an exporter for the boards wired to
  # this one. Each group in exporter.resources is one place's worth of
  # resources (e.g. a USBSerialPort matched on its udev properties, listed
  # with `udevadm info /dev/ttyUSB0`). None yet: no hardware is wired up.
  services.labgrid = {
    coordinator.enable = true;
    exporter.enable = true;
    exporter.resources = { };
  };

  # Version the system was first installed with. Don't change it on upgrades.
  system.stateVersion = "26.11";
}
