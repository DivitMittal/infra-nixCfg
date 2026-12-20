# One default-route WireGuard tunnel per host. `exitVpn.provider` selects it:
#   none     no tunnel
#   mullvad  Mullvad relay, interface name `exit`
#   proton   Proton relay, interface name `exit`
#   warp     the existing WARP interface (L1 only); this module adds nothing
# `wg-quick up` / `down` (darwin: `sudo wg-quick up exit`) or
# `systemctl start wg-quick-exit` (NixOS) is the runtime switch. Changing
# provider is a rebuild. Tailscale is not a provider. Prefixes in
# `exitVpn.exempt` stay on the route that existed before the tunnel: Linux
# uses policy rules and Tailscale's fwmark, Darwin pins them with route(8).
# No DNS line, so MagicDNS and host resolvers stay.
#
# VPS2 used to call the interface `mullvad`. The first rebuild that moves it
# stops `wg-quick-mullvad` and starts `wg-quick-exit`.
{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}: let
  cfg = config.exitVpn;
  inherit (lib) mkEnableOption mkIf mkOption types optional concatMapStrings concatMapStringsSep escapeShellArg;
  active = cfg.provider == "mullvad" || cfg.provider == "proton";
  iface = "exit";
  ip = "${pkgs.iproute2}/bin/ip";
  portDir =
    if hostPlatform.isLinux
    then "/run/exit-vpn"
    else "/var/run/exit-vpn";
  familyOf = dest: if lib.hasInfix ":" dest then "-6" else "-4";
  linuxRules = action: concatMapStrings (dest: ''
    ${ip} ${familyOf dest} rule ${action} to ${escapeShellArg dest} lookup main pref 50 ${lib.optionalString (action == "del") "2>/dev/null || true"}
  '') cfg.exempt;
  linuxScript = pkgs.writeShellScript "exit-vpn-rules" ''
    set -euo pipefail
    mode=''${1:?exempt or restore}
    case "$mode" in
    exempt)
      ${linuxRules "del"}
      ${linuxRules "add"}
      ${ip} -4 rule del fwmark 0x80000 lookup main pref 50 2>/dev/null || true
      ${ip} -4 rule add fwmark 0x80000 lookup main pref 50
      ${ip} -6 rule del fwmark 0x80000 lookup main pref 50 2>/dev/null || true
      ${ip} -6 rule add fwmark 0x80000 lookup main pref 50
      ;;
    restore)
      ${linuxRules "del"}
      ${ip} -4 rule del fwmark 0x80000 lookup main pref 50 2>/dev/null || true
      ${ip} -6 rule del fwmark 0x80000 lookup main pref 50 2>/dev/null || true
      ;;
    *)
      printf 'exit-vpn: unknown mode %s\n' "$mode" >&2
      exit 1
      ;;
    esac
  '';
  prefixArgs = concatMapStringsSep " " escapeShellArg cfg.exempt;
  darwinScript = pkgs.writeShellScript "exit-vpn-darwin-routes" ''
    set -euo pipefail
    state=${portDir}
    prefixes=(${prefixArgs})
    mode=''${1:?prepare, apply, or restore}

    v4_mask() {
      prefix=$1
      mask_int=$(( (0xffffffff << (32 - prefix)) & 0xffffffff ))
      printf '%d.%d.%d.%d' \
        $(( (mask_int >> 24) & 255 )) \
        $(( (mask_int >> 16) & 255 )) \
        $(( (mask_int >> 8) & 255 )) \
        $(( mask_int & 255 ))
    }

    route4() {
      action=$1 dest=$2 gw=''${3:-}
      addr=''${dest%/*}
      prefix=''${dest#*/}
      [ "$addr" != "$dest" ] || prefix=32
      if [ "$prefix" -eq 32 ]; then
        if [ "$action" = add ]; then
          /sbin/route -q -n add -host "$addr" "$gw"
        else
          /sbin/route -q -n delete -host "$addr"
        fi
      elif [ "$action" = add ]; then
        /sbin/route -q -n add -net "$addr" -netmask "$(v4_mask "$prefix")" "$gw"
      else
        /sbin/route -q -n delete -net "$addr" -netmask "$(v4_mask "$prefix")"
      fi
    }

    route6() {
      action=$1 dest=$2 gw=''${3:-}
      addr=''${dest%/*}
      prefix=''${dest#*/}
      [ "$addr" != "$dest" ] || prefix=128
      if [ "$action" = add ]; then
        /sbin/route -q -n add -inet6 "$addr" -prefixlen "$prefix" "$gw"
      else
        /sbin/route -q -n delete -inet6 "$addr" -prefixlen "$prefix"
      fi
    }

    case "$mode" in
    prepare)
      mkdir -p "$state"
      /sbin/route -n get -inet default > "$state/route4"
      /usr/bin/awk '/gateway:/ {print $2; exit}' "$state/route4" > "$state/gw4"
      /usr/bin/awk '/interface:/ {print $2; exit}' "$state/route4" > "$state/gwif4"
      if /sbin/route -n get -inet6 default > "$state/route6" 2>/dev/null; then
        /usr/bin/awk '/gateway:/ {print $2; exit}' "$state/route6" > "$state/gw6"
        /usr/bin/awk '/interface:/ {print $2; exit}' "$state/route6" > "$state/gwif6"
      else
        : > "$state/gw6"
        : > "$state/gwif6"
      fi
      ;;
    apply)
      gw4=$(cat "$state/gw4")
      if6=$(cat "$state/gwif6" 2>/dev/null || true)
      gw6=$(cat "$state/gw6" 2>/dev/null || true)
      [ -n "$gw4" ] || { printf 'exit-vpn: no IPv4 gateway captured\n' >&2; exit 1; }
      case "$gw6" in
        "" | *%*) ;;
        fe80:*) gw6="''${gw6}%''${if6}" ;;
      esac
      for dest in "''${prefixes[@]}"; do
        case "$dest" in
          *:*)
            if [ -z "$gw6" ]; then
              printf 'exit-vpn: skipping %s, no IPv6 gateway\n' "$dest" >&2
              continue
            fi
            route6 delete "$dest" >/dev/null 2>&1 || true
            route6 add "$dest" "$gw6"
            ;;
          *)
            route4 delete "$dest" >/dev/null 2>&1 || true
            route4 add "$dest" "$gw4"
            ;;
        esac
      done
      ;;
    restore)
      for dest in "''${prefixes[@]}"; do
        case "$dest" in
          *:*) route6 delete "$dest" >/dev/null 2>&1 || true ;;
          *) route4 delete "$dest" >/dev/null 2>&1 || true ;;
        esac
      done
      ;;
    *)
      printf 'exit-vpn: unknown mode %s\n' "$mode" >&2
      exit 1
      ;;
    esac
  '';
  routeHooks =
    if hostPlatform.isLinux
    then {
      postUp = "${linuxScript} exempt";
      preDown = "${linuxScript} restore";
    }
    else if hostPlatform.isDarwin
    then {
      preUp = "${darwinScript} prepare";
      postUp = "${darwinScript} apply";
      preDown = "${darwinScript} restore";
    }
    else {};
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
      type = types.enum ["none" "mullvad" "proton" "warp"];
      default = "none";
      description = ''
        Which tunnel owns the public default route. `warp` keeps a host's
        existing WARP interface and does not create `exit`.
      '';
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
    exempt = mkOption {
      type = types.listOf types.str;
      default = [
        "100.64.0.0/10"
        "fd7a:115c:a1e0::/48"
        "192.168.2.0/24"
      ];
      defaultText = lib.literalExpression ''
        [
          "100.64.0.0/10" # Tailscale
          "fd7a:115c:a1e0::/48" # Tailscale
          "192.168.2.0/24" # home LAN, flake/network/topology.nix
        ]
      '';
      example = [
        "100.64.0.0/10"
        "fd7a:115c:a1e0::/48"
        "192.168.2.0/24"
        "10.1.0.0/24"
      ];
      description = ''
        Destinations that stay on the route that existed before this tunnel
        came up. The default is Tailscale plus the home LAN. Setting this
        option replaces the whole list, so repeat any default you still want.
        Linux installs an `ip rule` at pref 50 for each prefix and for
        Tailscale's fwmark 0x80000. Darwin has no equivalent fwmark; PreUp
        records the current default gateway and PostUp pins these prefixes
        to it with `route`.
      '';
    };
    portForward = mkEnableOption ''
      Proton NAT-PMP renewal against 10.2.0.1. Requires provider = "proton"
      and a certificate minted with port forwarding. Writes the public port
      to ${portDir}/port
    '';
    portRenewal = mkOption {
      type = types.package;
      internal = true;
      readOnly = true;
      default = portScript;
      description = "NAT-PMP renewal script used by the platform service.";
    };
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
      description = "Local UDP listen port. Opened in the NixOS firewall when set.";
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
      networking.wg-quick.interfaces.${iface} =
        {
          inherit (cfg) autostart address listenPort;
          inherit (cfg) privateKeyFile;
          peers = [
            {
              inherit (cfg.peer) publicKey endpoint persistentKeepalive;
              allowedIPs = ["0.0.0.0/0"] ++ optional cfg.ipv6 "::/0";
            }
          ];
        }
        // routeHooks;
    })
    (mkIf (active && cfg.portForward) {
      environment.systemPackages = [cfg.portRenewal];
    })
  ];
}
