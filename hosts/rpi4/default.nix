# System configuration for the Raspberry Pi 4B (headless, managed over SSH).
{ ... }:

{
  imports = [
    ./hardware.nix
    ../../modules/base.nix
    ../../modules/tailscale-exit-node.nix
  ];

  networking.hostName = "rpi4";

  # Version the system was first installed with. Don't change it on upgrades.
  system.stateVersion = "26.11";
}
