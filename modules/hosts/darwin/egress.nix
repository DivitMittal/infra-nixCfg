# `egress NAME|off|status`: one wg-quick tunnel at a time, switched without a
# rebuild. See utils/egress.sh.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.networking.egress;
in {
  options.networking.egress.tunnels = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = {};
    example = {proton = "/run/agenix/proton.conf";};
    description = ''
      wg-quick profiles by tunnel name. The file's basename must be NAME.conf.
      Each profile needs a DNS line and ::/0 in AllowedIPs. Read at switch time
      as root, so nothing secret reaches the store.
    '';
  };

  config = lib.mkIf (cfg.tunnels != {}) {
    assertions = [
      {
        assertion = lib.all (name: baseNameOf cfg.tunnels.${name} == "${name}.conf") (lib.attrNames cfg.tunnels);
        message = "networking.egress.tunnels.NAME must point at a file called NAME.conf.";
      }
    ];
    environment.systemPackages = [
      (pkgs.writeShellApplication {
        name = "egress";
        runtimeInputs = [pkgs.wireguard-tools pkgs.wireguard-go];
        runtimeEnv.EGRESS_TUNNELS = lib.concatStringsSep " " (lib.mapAttrsToList (name: file: "${name}=${file}") cfg.tunnels);
        text = builtins.readFile ../../../utils/egress.sh;
      })
    ];
  };
}
