{
  lib,
  wanMode,
  ...
}: let
  # Cloudflared WARP proxy — declarative only, disabled by default.
  #
  # Architecture:
  #   - proxy-dns mode on 127.0.0.1:5053 and 192.168.2.1:5053
  #   - Upstream: 1.1.1.1 (Cloudflare's public DNS, no WARP client auth needed)
  #   - procd service, disabled by default — enable with:
  #       uci set cloudflared.main.enabled=1
  #       uci commit cloudflared
  #       /etc/init.d/cloudflared start
  #   - LAN hosts route DNS to 192.168.2.1:5053 to use it
  #
  # To enable all internet traffic via WARP (ad hoc):
  #   1. uci set cloudflared.main.enabled=1 && uci commit cloudflared
  #   2. /etc/init.d/cloudflared start
  #   3. uci set mwan3.default_rule.use_policy=balanced_warp
  #      (after adding a warp member to mwan3, or use ip rule directly)
  #
  # To update the cloudflared version, change the string below and redeploy.
  cloudflaredVersion = "2026.10.3";

  isDmz = wanMode == "dmz";
in {
  # cloudflared is not in any OpenWrt APK repo, so it is NOT listed in
  # `uci.packages` — the 70-warp reconcile.d hook installs it from the
  # upstream GitHub release as a static binary, and reconcile-apk-world
  # would flag the missing package as unreconcilable drift on every deploy.
  uci.files = lib.optionals isDmz [
    {
      # Downloads the cloudflared static binary and installs the procd service
      # config + cloudflared.yml. Idempotent: skips download if the binary
      # already exists and matches the declared version.
      path = "/etc/nuci/reconcile.d/70-warp";
      executable = true;
      content = ''
        #!/bin/sh
        set -eu

        binary="/usr/bin/cloudflared"
        expected_version="${cloudflaredVersion}"
        expected_sum="''${CLOUDFLARED_SHA256:-}"

        if [ -x "$binary" ]; then
          current_version="$("$binary" --version 2>&1 | head -n1 | grep -oP '\d+\.\d+\.\d+' || true)"
          if [ "$current_version" = "$expected_version" ]; then
            if [ -n "$expected_sum" ]; then
              actual_sum="$(sha256sum "$binary" | awk '{print $1}')"
              if [ "$actual_sum" = "$expected_sum" ]; then
                echo "cloudflared $expected_version already installed, skipping download."
                exit 0
              fi
            else
              echo "cloudflared $expected_version already installed (no checksum to verify), skipping download."
              exit 0
            fi
          fi
        fi

        echo "Downloading cloudflared $expected_version..."
        tmpdir="$(mktemp -d)"
        trap 'rm -rf "$tmpdir"' EXIT INT TERM HUP
        cd "$tmpdir"

        url="https://github.com/cloudflare/cloudflared/releases/download/${expected_version}/cloudflared-linux-amd64"
        wget -q --https-only --show-progress -O cloudflared "$url" || {
          echo "Failed to download cloudflared from $url" >&2
          exit 1
        }

        chmod +x cloudflared
        install -m 0755 cloudflared "$binary"

        echo "cloudflared $expected_version installed to $binary"

        # procd service config — disabled by default.
        # Enable with: uci set cloudflared.main.enabled=1 && uci commit cloudflared
        uci -q delete cloudflared.main 2>/dev/null || true
        uci set cloudflared=main
        uci set cloudflared.main=service
        uci set cloudflared.main.enabled=0
        uci set cloudflared.main.procd=cloudflared
        uci set cloudflared.main.respawn='
          ${cloudflared} -C /etc/config/cloudflared/cloudflared.yml
          respawn
        '
        uci commit cloudflared

        # cloudflared config — proxy-dns only, no tunnel credentials needed.
        config_dir="/etc/config/cloudflared"
        mkdir -p "$config_dir"
        cat > "$config_dir/cloudflared.yml" <<'CLOUDFLARED_EOF'
proxy-dns: true
proxy-dns-address: 127.0.0.1
proxy-dns-port: 5053
proxy-dns-upstream:
  - https://1.1.1.1/dns-query
  - https://1.0.0.1/dns-query
proxy-dns-dns:
  - 1.1.1.1
  - 1.0.0.1
CLOUDFLARED_EOF

        echo "cloudflared procd service configured (disabled). Enable with: uci set cloudflared.main.enabled=1 && uci commit cloudflared && /etc/init.d/cloudflared start"
      '';
    }
    {
      # Firewall rule: allow LAN hosts to reach cloudflared's DNS proxy port.
      # No effect while the service is disabled; activates on enable.
      path = "/etc/nuci/reconcile.d/71-warp-firewall";
      executable = true;
      content = ''
        #!/bin/sh
        set -eu
        changed=0

        zone_has() {
          uci -q get firewall.@zone[1].network | tr ' ' '\n' | grep -qx "$1"
        }
        zone_add() {
          if ! zone_has "$1"; then
            uci add_list firewall.@zone[1].network="$1"
            changed=1
          fi
        }

        # cloudflared binds to 192.168.2.1:5053 for LAN clients.
        # The procd service creates an 'nf_tproxy_load_rule' iptables rule group
        # when proxy-dns listens on a non-loopback address. Pre-create the
        # required chain so the service starts cleanly.
        if ! iptables -L CLOUDFLARE 2>/dev/null | grep -q "Chain CLOUDFLARE"; then
          iptables -N CLOUDFLARE 2>/dev/null || true
        fi

        # Open TCP/5053 and UDP/5053 from the LAN zone for DNS queries.
        uci -q delete firewall.cloudflared_dns 2>/dev/null || true
        uci set firewall.cloudflared_dns=rule
        uci set firewall.cloudflared_dns.name='Allow-WARP-DNS'
        uci set firewall.cloudflared_dns.src='lan'
        uci set firewall.cloudflared_dns.dest='*'
        uci set firewall.cloudflared_dns.proto='tcp udp'
        uci set firewall.cloudflared_dns.dest_port='5053'
        uci set firewall.cloudflared_dns.target='ACCEPT'
        uci commit firewall

        /etc/init.d/firewall reload
        echo "cloudflared DNS proxy firewall rule configured."
      '';
    }
  ];
}
