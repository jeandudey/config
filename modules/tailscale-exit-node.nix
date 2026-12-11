# Tailscale exit node: other tailnet devices can route all their internet
# traffic through this machine. The route still has to be approved once in
# the admin console (Machines > <host> > Edit route settings).
#
# Both boards uplink on the wired interface `end0`.
{ pkgs, ... }:

{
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
}
