# Settings shared by every headless board: admin user with SSH keys, mDNS,
# Nix settings and housekeeping. Hosts add their hostname, hardware and
# services on top.
{ lib, pkgs, ... }:

let
  # Login user.
  adminUser = "jeandudey";

  # Public keys allowed to log in as ${adminUser}. Every *.pub file in ../keys
  # is added. See README.md for how to generate a post-quantum key.
  keyDir = ../keys;
  authorizedKeyFiles = map (name: keyDir + "/${name}") (
    lib.filter (name: lib.hasSuffix ".pub" name) (lib.attrNames (builtins.readDir keyDir))
  );
in
{
  imports = [
    ./ssh.nix
    ./tailscale.nix
  ];

  # Without a key the image would boot into a machine nobody can log in to.
  assertions = [
    {
      assertion = authorizedKeyFiles != [ ];
      message = ''
        No SSH public key found. Generate one as described in README.md and
        save the .pub file in keys/ (then `git add` it, or the flake won't see it).
      '';
    }
  ];

  networking = {
    useNetworkd = true;
    useDHCP = true;
    firewall.enable = true;
  };

  # Lets you reach the board as <hostname>.local without knowing its IP.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
    };
  };

  time.timeZone = "Europe/Madrid";
  i18n.defaultLocale = "en_US.UTF-8";

  users.mutableUsers = false;
  users.users.${adminUser} = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keyFiles = authorizedKeyFiles;
  };
  # The account has no password (SSH keys only), so sudo can't ask for one.
  security.sudo.wheelNeedsPassword = false;

  # Newest Nix release in nixpkgs rather than the (older) default `pkgs.nix`.
  nix.package = pkgs.nixVersions.latest;

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # Allows `nixos-rebuild --target-host` deployments from another machine.
    trusted-users = [ "@wheel" ];
  };

  # Low-maintenance housekeeping.
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
  nix.optimise.automatic = true;
  zramSwap.enable = true; # helps small boards during rebuilds
  services.fstrim.enable = true;
  services.journald.settings.Journal.SystemMaxUse = "200M";

  environment.systemPackages = with pkgs; [
    git
    btop
    usbutils # lsusb
    vim
    zstd
  ];
}
