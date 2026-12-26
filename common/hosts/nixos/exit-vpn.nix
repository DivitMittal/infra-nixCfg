# One default-route WireGuard tunnel for a NixOS host. `exitVpn.provider` selects it:
#   none     no tunnel
#   mullvad  Mullvad relay
#   proton   Proton relay
# The interface is `exit`; `systemctl start|stop wg-quick-exit` is the runtime
# switch, and changing provider is a rebuild. Macs switch between several tunnels
# with modules/hosts/darwin/egress.nix instead. No DNS line, so MagicDNS and host
# resolvers stay.
#
# VPS2 used to call the interface `mullvad`. The first rebuild that moves it
# stops `wg-quick-mullvad` and starts `wg-quick-exit`.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.exitVpn;
  inherit (lib) mkEnableOption mkIf mkOption types optional optionalString concatMapStringsSep;
  active = cfg.provider == "mullvad" || cfg.provider == "proton";
  iface = "exit";
  ip = "${pkgs.iproute2}/bin/ip";
  portDir = "/run/exit-vpn";
  # Tailscale keeps its routes (100.64.0.0/10, its ULA /48 and accepted subnet
  # routes) in table 52, but wg-quick's catch-all rule can land ahead of the rule
  # that looks there. Put table 52 first, minus any exit-node default route, and
  # keep tailscaled's own marked packets on the physical route. Both rules match
  # nothing on a host without tailscaled.
  tailscaleRules = up:
    concatMapStringsSep "\n" (rule:
      "${ip} ${rule "del"} 2>/dev/null || true"
      + optionalString up "\n${ip} ${rule "add"}") (lib.concatMap (family: [
      (action: "${family} rule ${action} pref 50 fwmark 0x80000/0xff0000 lookup main")
      (action: "${family} rule ${action} pref 51 lookup 52 suppress_prefixlength 0")
    ]) ["-4" "-6"]);
  portScript = pkgs.writeShellApplication {
    name = "exit-vpn-port";
    runtimeInputs = [pkgs.libnatpmp pkgs.wireguard-tools pkgs.coreutils];
    text = ''
      gw=10.2.0.1
      while true; do
        if ! wg show ${iface} >/dev/null 2>&1; then
          rm -f ${portDir}/port
          sleep 5
          continue
        fi
        udp=$(natpmpc -a 1 0 udp 60 -g "$gw") || { sleep 5; continue; }
        natpmpc -a 1 0 tcp 60 -g "$gw" >/dev/null || { sleep 5; continue; }
        port=$(printf '%s\n' "$udp" | sed -n 's/.*Mapped public port \([0-9][0-9]*\).*/\1/p' | head -n 1)
        if [ -n "$port" ]; then
          mkdir -p ${portDir}
          printf '%s\n' "$port" > ${portDir}/port
        fi
        sleep 45
      done
    '';
  };
in {
  options.exitVpn = {
    provider = mkOption {
      type = types.enum ["none" "mullvad" "proton"];
      default = "none";
      description = "Which provider's tunnel owns the public default route.";
    };
    autostart = mkOption {
      type = types.bool;
      default = false;
      description = "Bring the tunnel up at boot. Clients stay down until asked.";
    };
    ipv6 = mkOption {
      type = types.bool;
      default = false;
      description = "Also route public IPv6 through the tunnel. Off leaves ::/0 on the host.";
    };
    portForward = mkEnableOption ''
      Proton NAT-PMP renewal against 10.2.0.1. Requires provider = "proton"
      and a certificate minted with port forwarding. Writes the public port
      to ${portDir}/port
    '';
    privateKeyFile = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "agenix-decrypted WireGuard private key. Not copied into the Nix store.";
    };
    address = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Tunnel addresses, for example 10.64.205.203/32.";
    };
    listenPort = mkOption {
      type = types.nullOr types.port;
      default = null;
      description = "Local UDP listen port. Opened in the firewall when set.";
    };
    peer = mkOption {
      type = types.nullOr (types.submodule {
        options = {
          publicKey = mkOption {type = types.str;};
          endpoint = mkOption {type = types.str;};
          persistentKeepalive = mkOption {
            type = types.ints.between 0 65535;
            default = 25;
          };
        };
      });
      default = null;
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = cfg.portForward -> cfg.provider == "proton";
          message = "exitVpn.portForward is only valid when provider = \"proton\".";
        }
      ];
    }
    (mkIf active {
      assertions = [
        {
          assertion = cfg.privateKeyFile != null && cfg.address != [] && cfg.peer != null;
          message = "exitVpn.${cfg.provider} needs privateKeyFile, address, and peer.";
        }
      ];
      networking.wg-quick.interfaces.${iface} = {
        inherit (cfg) autostart address listenPort;
        inherit (cfg) privateKeyFile;
        postUp = "set -e\n${tailscaleRules true}";
        preDown = tailscaleRules false;
        peers = [
          {
            inherit (cfg.peer) publicKey endpoint persistentKeepalive;
            allowedIPs = ["0.0.0.0/0"] ++ optional cfg.ipv6 "::/0";
          }
        ];
      };
    })
    (mkIf (active && cfg.listenPort != null) {
      networking.firewall.allowedUDPPorts = [cfg.listenPort];
    })
    (mkIf (active && cfg.portForward) {
      environment.systemPackages = [portScript];
      systemd.services.exit-vpn-port = {
        description = "Renew the Proton NAT-PMP lease on exit";
        after = ["wg-quick-exit.service"];
        bindsTo = ["wg-quick-exit.service"];
        partOf = ["wg-quick-exit.service"];
        wantedBy = ["wg-quick-exit.service"];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${portScript}/bin/exit-vpn-port";
          Restart = "on-failure";
          RuntimeDirectory = "exit-vpn";
        };
      };
    })
  ];
}
