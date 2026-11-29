{
  lib,
  wanMode,
  ...
}: let
  # Cloudflare WARP for the whole LAN, on demand. Declared on every deploy,
  # but never started automatically.
  #
  # WireGuard to Cloudflare's WARP endpoint, using a free account registered
  # with wgcf (https://github.com/ViRb3/wgcf). No Cloudflare Zero Trust org.
  # The wgcf profile (it holds the private key) is a secret:
  # secrets/network/T1-T640-warp-profile.age, pushed to
  # /etc/nuci/warp-profile.conf by flake/network/openwrt/openwrt-t1-t640.nix's
  # set_warp_profile. The hook below turns it into UCI.
  #
  #   ssh root@192.168.2.1 ifup warp     # all LAN internet traffic via WARP
  #   ssh root@192.168.2.1 ifdown warp   # back to the normal WAN
  #
  # auto=0 keeps it down at boot and across network reloads, so a reboot
  # always returns to the normal WAN. While it is up, 0.0.0.0/1 + 128.0.0.0/1
  # (and ::/1 + 8000::/1) via warp beat the WAN default route without
  # replacing it. netifd pins a host route to the WARP endpoint over the
  # WAN, so the tunnel never routes itself.
  #
  # DMZ mode only: in PPPoE mode mwan3 policy-routes all traffic through its
  # own tables, which would bypass these routes.
  #
  # Regenerating the account (one-time setup was done 2026-11-28):
  #   nix run nixpkgs#wgcf -- register --accept-tos && nix run nixpkgs#wgcf -- generate
  #   then in infra-nixCfg-secrets: ragenix -e secrets/network/T1-T640-warp-profile.age
  #   (paste wgcf-profile.conf), nix flake update infra-nixCfg-secrets here,
  #   and redeploy with nix run .#t1-t640-router root@192.168.2.1.
  isDmz = wanMode == "dmz";
in {
  # Baked into the image too (flake/network/openwrt/openwrt-images.nix). Declared here so the
  # requirement is explicit; the hook installs them on an older image.
  uci.packages = ["kmod-wireguard" "wireguard-tools"];

  uci.files = lib.optionals isDmz [
    {
      path = "/etc/nuci/reconcile.d/70-warp";
      executable = true;
      content = ''
        #!/bin/sh
        set -eu

        profile=/etc/nuci/warp-profile.conf
        if [ ! -r "$profile" ]; then
          echo "WARP: no profile at $profile, skipping (deploy did not inject one)" >&2
          exit 0
        fi

        # Guests booted from an image older than the wireguard packages.
        # netifd only learns new protocol handlers when it starts, so restart
        # it once after installing (brief network blip, deploy-time only).
        if [ ! -x /lib/netifd/proto/wireguard.sh ]; then
          echo "WARP: installing kmod-wireguard wireguard-tools"
          if apk add kmod-wireguard wireguard-tools; then
            /etc/init.d/network restart
          else
            echo "WARP: package install failed; interface is configured but cannot come up yet" >&2
          fi
        fi

        # First value of KEY inside [SECTION] of the wgcf profile.
        get() {
          awk -v sec="[$1]" -v key="$2" '
            /^\[/ { in_sec = ($0 == sec); next }
            in_sec && $1 == key { sub(/^[^=]*=[ \t]*/, ""); print; exit }
          ' "$profile"
        }
        split() { echo "$1" | tr ',' ' '; }

        private_key=$(get Interface PrivateKey)
        addresses=$(get Interface Address)
        dns=$(get Interface DNS)
        mtu=$(get Interface MTU)
        peer_key=$(get Peer PublicKey)
        endpoint=$(get Peer Endpoint)
        allowed=$(get Peer AllowedIPs)
        keepalive=$(get Peer PersistentKeepalive)

        if [ -z "$private_key" ] || [ -z "$peer_key" ] || [ -z "$endpoint" ]; then
          echo "WARP: $profile is missing PrivateKey, PublicKey or Endpoint" >&2
          exit 1
        fi

        for s in warp warp_peer warp_route_v4_lo warp_route_v4_hi warp_route_v6_lo warp_route_v6_hi; do
          uci -q delete "network.$s" || true
        done

        uci set network.warp=interface
        uci set network.warp.proto=wireguard
        uci set network.warp.auto=0
        uci set network.warp.private_key="$private_key"
        uci set network.warp.mtu="''${mtu:-1280}"
        for a in $(split "$addresses"); do uci add_list network.warp.addresses="$a"; done
        for d in $(split "$dns"); do uci add_list network.warp.dns="$d"; done

        uci set network.warp_peer=wireguard_warp
        uci set network.warp_peer.description=cloudflare-warp
        uci set network.warp_peer.public_key="$peer_key"
        uci set network.warp_peer.endpoint_host="''${endpoint%:*}"
        uci set network.warp_peer.endpoint_port="''${endpoint##*:}"
        # The guest sits behind R0's NAT; keep the mapping alive.
        uci set network.warp_peer.persistent_keepalive="''${keepalive:-25}"
        uci set network.warp_peer.route_allowed_ips=0
        for ip in $(split "$allowed"); do uci add_list network.warp_peer.allowed_ips="$ip"; done

        add_route() {
          uci set "network.$1=$2"
          uci set "network.$1.interface=warp"
          uci set "network.$1.target=$3"
        }
        add_route warp_route_v4_lo route 0.0.0.0/1
        add_route warp_route_v4_hi route 128.0.0.0/1
        add_route warp_route_v6_lo route6 ::/1
        add_route warp_route_v6_hi route6 8000::/1

        uci commit network

        # Forwarded LAN traffic needs the wan zone's masquerading on warp.
        zone=$(uci show firewall | sed -n "s/^firewall\.\(@zone\[[0-9]*\]\)\.name='wan'$/\1/p" | head -n1)
        if [ -z "$zone" ]; then
          echo "WARP: no firewall zone named wan" >&2
          exit 1
        fi
        if ! uci -q get "firewall.$zone.network" | tr ' ' '\n' | grep -qx warp; then
          uci add_list "firewall.$zone.network=warp"
          uci commit firewall
          /etc/init.d/firewall reload
        fi

        echo "WARP: configured, down. ifup warp to route all traffic via Cloudflare."
      '';
    }
  ];
}
