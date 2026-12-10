{
  lib,
  wanMode,
  ...
}: let
  # Per-destination TCP MSS clamp for servers whose path silently drops
  # full-size segments (no ICMP frag-needed comes back, so PMTUD can't help).
  #
  # proxion.in (api.proxion.in is a cliproxyapi provider on T3) stalls TLS at
  # any MSS above ~1410 even though 1492-byte DF pings to it pass: measured
  # 2026-11-29 from T1, route MTU 1450 → HTTP 200, 1460 → timeout. Mobile
  # data works because carriers already advertise MSS ~1360-1390. The WAN
  # MTU (1492, modules/network.nix) makes fw4's mtu_fix clamp to 1452, still
  # too big for this path, so clamp just these hosts to 1360 (1400 MTU).
  #
  # IP-based: if proxion.in's A record changes, update the set below
  # (dig +short proxion.in).
  #
  # DMZ only, like the WAN MTU: in PPPoE mode mwan3 owns the WAN egress.
  isDmz = wanMode == "dmz";

  mss = 1360;
  clampedHosts = [
    "178.83.59.218" # proxion.in, api.proxion.in
  ];

  # Pulled into fw4's `table inet fw4` via /etc/nftables.d/*.nft. The chain
  # runs at mangle priority + 1 so it applies after fw4's own mtu_fix (which
  # sets MSS to the route MTU) and wins. Clamps SYNs in both directions so
  # the client's SYN and the server's SYN-ACK both carry the lower MSS.
  nft = ''
    chain nuci_mss_clamp {
      type filter hook forward priority mangle + 1; policy accept;
      ip daddr { ${lib.concatStringsSep ", " clampedHosts} } tcp flags & (fin | syn | rst) == syn tcp option maxseg size > ${toString mss} tcp option maxseg size set ${toString mss} comment "nuci: per-host MSS clamp"
      ip saddr { ${lib.concatStringsSep ", " clampedHosts} } tcp flags & (fin | syn | rst) == syn tcp option maxseg size > ${toString mss} tcp option maxseg size set ${toString mss} comment "nuci: per-host MSS clamp"
    }
  '';
in {
  uci.files = lib.optionals isDmz [
    {
      path = "/etc/nuci/reconcile.d/50-mss-clamp";
      executable = true;
      content = ''
        #!/bin/sh
        set -eu

        dst=/etc/nftables.d/50-mss-clamp.nft
        tmp="$(mktemp /tmp/nuci-mss-clamp.XXXXXX)"
        trap 'rm -f "$tmp"' EXIT INT TERM HUP
        mkdir -p /etc/nftables.d
        cat > "$tmp" <<'NFT'
        ${nft}
        NFT

        if [ -f "$dst" ] && cmp -s "$tmp" "$dst"; then
          exit 0
        fi
        cp "$tmp" "$dst"
        /etc/init.d/firewall reload
        echo "MSS clamp: ${toString mss} for ${lib.concatStringsSep " " clampedHosts}"
      '';
    }
  ];
}
