{
  lib,
  wanMode,
  ...
}: let
  # WireGuard-based Cloudflare WARP — declarative, disabled by default.
  #
  # Uses wgcf (https://github.com/ViRb3/wgcf) to generate a WireGuard config
  # that points to Cloudflare's WARP endpoints. No Cloudflare Zero Trust
  # account needed.
  #
  # One-time setup:
  #   1. Install wgcf (on T1 or any machine with internet):
  #        nix-shell -p wgcf
  #   2. Register a WARP account:
  #        wgcf register        # creates wgcf-account.toml
  #   3. Generate the WireGuard profile:
  #        wgcf generate        # creates wgcf-profile.conf
  #   4. Store the profile in infra-nixCfg-secrets:
  #        cd infra-nixCfg-secrets
  #        ragenix -e secrets/network/T640-warp-profile.age
  #        (paste the contents of wgcf-profile.conf)
  #   5. Deploy — the deploy script picks it up automatically:
  #        nix run .#t640-router root@192.168.2.1
  #
  # Toggle on (ad hoc, ALL internet traffic through WARP):
  #   ssh root@192.168.2.1 "ifup warp"
  #
  # Toggle off (back to PPPoE / mwan3):
  #   ssh root@192.168.2.1 "ifdown warp"
  #
  # Why AllowedIPs=0.0.0.0/0:: all wgcf-generated profiles ship with
  # full-tunnel AllowedIPs, which captures everything. When the interface
  # is down, the default route falls back to mwan3's PPPoE balancing
  # normally. If you later want split-tunnel (only some traffic via WARP),
  # edit AllowedIPs in the deployed /etc/config/network or override via
  # the wgcf-profile.conf + redeploy.
  isDmz = wanMode == "dmz";
in {
  uci.files = lib.optionals isDmz [
    {
      # Reads the wgcf profile (injected from infra-nixCfg-secrets at deploy
      # time by flake/openwrt-t640.nix's set_warp_profile) and configures the
      # UCI wireguard interface. Does NOT start it — stays down until ifup.
      path = "/etc/nuci/reconcile.d/70-warp";
      executable = true;
      content = ''
        #!/bin/sh
        set -eu

        profile="/etc/nuci/warp-profile.conf"

        if [ ! -r "$profile" ]; then
          echo "WARP profile not found at $profile — deploy it from infra-nixCfg-secrets first (run wgcf register && wgcf generate, then ragenix -e secrets/network/T640-warp-profile.age)" >&2
          exit 0  # soft fail: profile may not exist yet, no harm
        fi

        # Parse wgcf WireGuard profile:
        #   [Interface]
        #   PrivateKey = ...
        #   Address = 172.16.0.2/32
        #   DNS = 1.1.1.1
        #
        #   [Peer]
        #   PublicKey = ...
        #   Endpoint = engage.cloudflareclient.com:2408
        #   AllowedIPs = 0.0.0.0/0, ::/0
        #   PersistentKeepalive = 25
        #
        # Uses awk section detection so field order in the profile doesn't
        # matter.

        awk_script='
        /^\[Interface\]/ { in_iface = 1; in_peer = 0; next }
        /^\[Peer\]/      { in_iface = 0; in_peer = 1; next }
        in_iface && /^PrivateKey[[:space:]]*=/      { gsub(/^[^=]+=[[:space:]]*/, ""); private_key = $0 }
        in_iface && /^Address[[:space:]]*=/         { gsub(/^[^=]+=[[:space:]]*/, ""); address = $0 }
        in_iface && /^DNS[[:space:]]*=/            { gsub(/^[^=]+=[[:space:]]*/, ""); dns = $0 }
        in_peer  && /^PublicKey[[:space:]]*=/      { gsub(/^[^=]+=[[:space:]]*/, ""); peer_public = $0 }
        in_peer  && /^Endpoint[[:space:]]*=/       { gsub(/^[^=]+=[[:space:]]*/, ""); endpoint = $0 }
        in_peer  && /^AllowedIPs[[:space:]]*=/     { gsub(/^[^=]+=[[:space:]]*/, ""); allowed_ips = $0 }
        in_peer  && /^PersistentKeepalive[[:space:]]*=/ { gsub(/^[^=]+=[[:space:]]*/, ""); keepalive = $0 }
        END { print private_key "\n" address "\n" dns "\n" peer_public "\n" endpoint "\n" allowed_ips "\n" keepalive }
        '

        read -r private_key address dns peer_public endpoint allowed_ips keepalive \
          < <(awk "$awk_script" "$profile")

        [ -n "$private_key" ] || {
          echo "WARP profile at $profile has no PrivateKey — is it a valid wgcf-profile.conf?" >&2
          exit 0
        }

        # Configure the WireGuard interface in UCI.
        uci -q delete network.warp 2>/dev/null || true
        uci set network.warp=interface
        uci set network.warp.proto='wireguard'
        uci set network.warp.private_key="$private_key"
        uci set network.warp.addresses="$address"
        [ -n "$dns" ] && uci set network.warp.dns="$dns"

        # Configure the peer.
        uci -q delete network.warp_peers 2>/dev/null || true
        uci set network.warp_peers='wireguard_warp'
        uci set network.warp_peers.warp=peer
        [ -n "$peer_public" ] && uci set network.warp_peers.warp.public_key="$peer_public"
        if [ -n "$endpoint" ]; then
          ep_host="${endpoint%%:*}"
          ep_port="${endpoint##*:}"
          [ "$ep_host" != "$ep_port" ] && uci set network.warp_peers.warp.endpoint_host="$ep_host"
          [ -n "$ep_port" ] && [ "$ep_host" != "$ep_port" ] && uci set network.warp_peers.warp.endpoint_port="$ep_port"
        fi
        if [ -n "$allowed_ips" ]; then
          uci -q delete network.warp_peers.warp.allowed_ips 2>/dev/null || true
          for ip in $(echo "$allowed_ips" | tr ',' ' '); do
            uci add_list network.warp_peers.warp.allowed_ips="$ip"
          done
        fi
        [ -n "$keepalive" ] && uci set network.warp_peers.warp.persistent_keepalive="$keepalive"

        uci commit network

        # IMPORTANT: do NOT ifup here. The interface stays down so normal
        # routing via PPPoE/mwan3 is unaffected. ifup warp when you want
        # all traffic through WARP.
        echo "WARP WireGuard interface configured (DOWN by default). ifup warp to route all traffic via WARP."
      '';
    }
  ];
}
