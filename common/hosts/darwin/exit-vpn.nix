# darwin half of common/hosts/all/exit-vpn.nix. launchd is not a NixOS option.
{
  config,
  lib,
  ...
}: let
  cfg = config.exitVpn;
  active = cfg.provider == "mullvad" || cfg.provider == "proton";
in {
  config = lib.mkIf (active && cfg.portForward) {
    launchd.daemons.exit-vpn-port = {
      script = "${cfg.portRenewal}/bin/exit-vpn-port";
      serviceConfig = {
        RunAtLoad = true;
        KeepAlive = true;
        StandardOutPath = "/var/log/exit-vpn-port.log";
        StandardErrorPath = "/var/log/exit-vpn-port.log";
      };
    };
  };
}
