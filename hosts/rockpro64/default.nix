# System configuration for the RockPro64 (headless, managed over SSH).
{ pkgs, ... }:

{
  imports = [
    ./hardware.nix
    ../../modules/base.nix
    ../../modules/tailscale-exit-node.nix
  ];

  networking.hostName = "rockpro64";

  # openocd for the debug probes wired to this board, run over SSH. Its udev
  # rules give the plugdev group access to the probes and their serial ports.
  environment.systemPackages = [ pkgs.openocd ];
  services.udev.packages = [ pkgs.openocd ];
  users.groups.plugdev = { };
  users.users.jeandudey.extraGroups = [ "plugdev" ];

  # Version the system was first installed with. Don't change it on upgrades.
  system.stateVersion = "26.11";
}
