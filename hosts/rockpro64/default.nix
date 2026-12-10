# System configuration for the RockPro64 (headless, managed over SSH).
{ pkgs, ... }:

{
  imports = [
    ./hardware.nix
    ../../modules/base.nix
    ../../modules/labgrid.nix
  ];

  networking.hostName = "rockpro64";

  # labgrid lab host: the coordinator and an exporter for the boards wired to
  # this one. Each group is one place's worth of resources.
  services.labgrid = {
    coordinator.enable = true;
    exporter.enable = true;
    exporter.resources = {
      # Placeholder: the first FTDI USB-serial adapter plugged in. To pin a
      # specific adapter, match on its serial number instead; list the
      # properties with `udevadm info /dev/ttyUSB0`.
      dut1 = {
        USBSerialPort = {
          match.ID_VENDOR_ID = "0403";
          speed = 115200;
        };
      };
    };
  };

  # Tailscale exit node: other tailnet devices can route all their internet
  # traffic through this board. The route still has to be approved once in
  # the admin console (Machines > rockpro64 > Edit route settings).
  services.tailscale = {
    useRoutingFeatures = "server"; # enables IPv4/IPv6 forwarding
    extraSetFlags = [ "--advertise-exit-node" ];
  };

  # Tailscale's recommended NIC offload settings for exit nodes and subnet
  # routers (UDP GRO forwarding); otherwise it warns that throughput through
  # the node is suboptimal.
  systemd.services.tailscale-udp-gro = {
    description = "Enable UDP GRO forwarding on end0 for Tailscale";
    wantedBy = [ "multi-user.target" ];
    bindsTo = [ "sys-subsystem-net-devices-end0.device" ];
    after = [ "sys-subsystem-net-devices-end0.device" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.ethtool}/bin/ethtool -K end0 rx-udp-gro-forwarding on rx-gro-list off";
    };
  };

  # Version the system was first installed with. Don't change it on upgrades.
  system.stateVersion = "26.11";
}
