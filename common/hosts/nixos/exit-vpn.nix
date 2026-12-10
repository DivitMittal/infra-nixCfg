# NixOS half of common/hosts/all/exit-vpn.nix. firewall and systemd are not
# options on darwin, so they stay in this directory.
{
  config,
  lib,
  ...
}: let
  cfg = config.exitVpn;
  active = cfg.provider == "mullvad" || cfg.provider == "proton";
in {
  config = lib.mkMerge [
    (lib.mkIf (active && cfg.listenPort != null) {
      networking.firewall.allowedUDPPorts = [cfg.listenPort];
    })
    (lib.mkIf (active && cfg.portForward) {
      systemd.services.exit-vpn-port = {
        description = "Renew the Proton NAT-PMP lease on exit";
        after = ["wg-quick-exit.service"];
        bindsTo = ["wg-quick-exit.service"];
        partOf = ["wg-quick-exit.service"];
        wantedBy = ["wg-quick-exit.service"];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${cfg.portRenewal}/bin/exit-vpn-port";
          Restart = "on-failure";
          RuntimeDirectory = "exit-vpn";
        };
      };
    })
  ];
}
