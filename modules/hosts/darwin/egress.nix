# `egress NAME|off|status`: send this Mac through one of its WireGuard tunnels,
# switched without a rebuild, with sites and apps split as common/egress/split.nix
# says. sing-box runs as a launchd job; utils/egress.sh drives it.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.networking.egress;
  inherit (lib) mkOption types;

  shared = import ../../../common/egress {
    inherit lib;
    inherit (cfg) split;
    platform = "darwin";
  };
  job = "org.nixos.egress";
  tun = "utun90";

  # Away from home the router is out of reach, as it is with `egress off`.
  base = shared.base {};
  fragments =
    shared.fragments
    // {
      base =
        base
        // {
          inbounds = [
            {
              type = "tun";
              tag = "tun-in";
              interface_name = tun;
              address = shared.tunAddress;
              auto_route = true;
              route_exclude_address = shared.local4 ++ shared.local6;
            }
          ];
        };
    };

  egress = pkgs.writeShellApplication {
    name = "egress";
    runtimeInputs = [
      cfg.package
      (pkgs.writeShellScriptBin "egress-endpoint" ''
        exec ${lib.getExe pkgs.python3} -B ${../../../common/egress/wireguard.py} "$@"
      '')
    ];
    runtimeEnv = {
      EGRESS_TUNNELS = lib.concatStringsSep " " (lib.mapAttrsToList (name: t:
          "${name}=${t.profile}" + lib.optionalString (t.privateKeyFile != null) ":${t.privateKeyFile}")
        cfg.tunnels);
      EGRESS_ROUTED = lib.concatStringsSep " " shared.routed;
      EGRESS_CONFIG = pkgs.linkFarm "egress-config" (lib.mapAttrs' (name: value:
          lib.nameValuePair "${name}.json" (pkgs.writeText "${name}.json" (builtins.toJSON value)))
        fragments);
      EGRESS_JOB = job;
      EGRESS_TUN = tun;
    };
    text = builtins.readFile ../../../utils/egress.sh;
  };
in {
  options.networking.egress = {
    package = lib.mkPackageOption pkgs "sing-box" {};
    split = mkOption {
      type = types.attrsOf (types.attrsOf (types.listOf types.str));
      default = import ../../../common/egress/split.nix;
      defaultText = "common/egress/split.nix";
      description = "Sites and apps that do not follow the chosen tunnel, by exit.";
    };
    tunnels = mkOption {
      default = {};
      example = {proton.profile = "/run/agenix/proton.conf";};
      description = ''
        Tunnels by provider: mullvad, proton or warp. Profiles are read as root
        when `egress` switches, so nothing secret reaches the store.
      '';
      type = types.attrsOf (types.submodule {
        options = {
          profile = mkOption {
            type = types.str;
            description = "wg-quick profile with one peer. Its DNS line is ignored.";
          };
          privateKeyFile = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = "File with the private key, when the profile has none.";
          };
        };
      });
    };
  };

  config = lib.mkIf (cfg.tunnels != {}) {
    assertions = [
      {
        assertion = lib.all (name: lib.elem name shared.providers) (lib.attrNames cfg.tunnels);
        message = "networking.egress.tunnels: names must be among ${toString shared.providers}.";
      }
    ];
    environment.systemPackages = [egress];
    launchd.daemons.egress.serviceConfig = {
      Label = job;
      ProgramArguments = [(lib.getExe egress) "run"];
      RunAtLoad = true;
      # `egress` creates this directory to start sing-box and removes it to stop it.
      KeepAlive.PathState."/var/run/egress/config" = true;
      ThrottleInterval = 1;
      StandardOutPath = "/var/log/egress.log";
      StandardErrorPath = "/var/log/egress.log";
    };
  };
}
