# Tailscale client. The node is logged in once by hand (`sudo tailscale up`)
# so no auth key has to live in this public repository; the login state is
# kept in /var/lib/tailscale and survives deploys and reboots.
{ ... }:

{
  services.tailscale = {
    enable = true;
    # UDP 41641 for direct (peer-to-peer) connections instead of DERP relays.
    openFirewall = true;
    disableUpstreamLogging = true;
  };

  # Traffic arriving over the tailnet is already authenticated by Tailscale.
  # SSH still requires the SSH key on top of that.
  networking.firewall.trustedInterfaces = [ "tailscale0" ];

  # Tailscale's packets come back on a different interface than they left on,
  # which strict reverse-path filtering would drop.
  networking.firewall.checkReversePath = "loose";
}
