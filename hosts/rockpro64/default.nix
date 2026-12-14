# System configuration for the RockPro64 (headless, managed over SSH).
{ config, ... }:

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
  # resources, matched on udev properties (`udevadm info /dev/ttyACM0`). Match
  # on USB IDs and serial number, not ID_PATH, so boards can change USB port.
  services.labgrid = {
    coordinator.enable = true;
    exporter.enable = true;
    exporter.resources = {
      launchxl-cc1312r1 = config.lib.labgrid.xds110Launchpad "L2100780";
    };
  };

  # Use the debug probes over SSH (see modules/labgrid.nix).
  users.users.jeandudey.extraGroups = [ "plugdev" ];

  # Version the system was first installed with. Don't change it on upgrades.
  system.stateVersion = "26.11";
}
