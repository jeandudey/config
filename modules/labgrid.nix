# labgrid (https://labgrid.readthedocs.io) exporter: publishes this machine's
# serial ports, power switches, etc. to labgrid clients through a coordinator.
# nixpkgs ships a module for the coordinator (services.labgrid.coordinator)
# but none for the exporter, so this adds services.labgrid.exporter.
#
# The coordinator and the exporter's ser2net ports listen on all interfaces,
# but the firewall only lets them through on tailscale0 (a trusted interface,
# see tailscale.nix), so only tailnet devices can reach them. From another
# tailnet machine:
#
#   export LG_COORDINATOR=<host>:20408
#   labgrid-client resources
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.labgrid;
  # Same labgrid as the coordinator module (services.labgrid.coordinator.package).
  labgrid = cfg.coordinator.package;
  yaml = pkgs.formats.yaml { };
in
{
  options.services.labgrid = {
    exporter = {
      enable = lib.mkEnableOption "the labgrid exporter";

      coordinator = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1:20408";
        description = "Address (host:port) of the coordinator to register with.";
      };

      hostname = lib.mkOption {
        type = lib.types.str;
        default = config.networking.hostName;
        description = ''
          Name published to clients for reaching the exported resources
          (ser2net ports). The Tailscale MagicDNS name works across the tailnet.
        '';
      };

      resources = lib.mkOption {
        type = yaml.type;
        default = { };
        description = ''
          Exporter resource configuration (the exporter YAML), as an attribute
          set: groups of resources, each usually one device under test.
        '';
      };
    };
  };

  config = lib.mkIf cfg.exporter.enable {
    # labgrid-client on the board itself, handy for checking the setup.
    environment.systemPackages = [ labgrid ];

    systemd.services.labgrid-exporter = {
      description = "labgrid exporter";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ] ++ lib.optional cfg.coordinator.enable "labgrid-coordinator.service";
      # Serial ports are exported through ser2net.
      path = [ pkgs.ser2net ];
      serviceConfig = {
        ExecStart = lib.escapeShellArgs [
          "${labgrid}/bin/labgrid-exporter"
          "--coordinator"
          cfg.exporter.coordinator
          "--hostname"
          cfg.exporter.hostname
          (yaml.generate "labgrid-exporter.yaml" cfg.exporter.resources)
        ];
        DynamicUser = true;
        # Access to USB serial adapters (/dev/ttyUSB*, /dev/ttyACM*).
        SupplementaryGroups = [ "dialout" ];
        StateDirectory = "labgrid-exporter";
        Environment = "HOME=/var/lib/labgrid-exporter";
        # The exporter exits when it loses the coordinator; keep retrying.
        Restart = "always";
        RestartSec = 5;
      };
    };
  };
}
