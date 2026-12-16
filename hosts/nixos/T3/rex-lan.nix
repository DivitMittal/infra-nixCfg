# Pairs with home/tty/_rex-lan.nix: Rex's anonymous listener is reachable
# only from M1 on the LAN (fixed lease 192.168.2.7 in
# hosts/openwrt/R1/modules/network.nix). Over the tailnet M1 arrives via
# T1's subnet route, which SNATs to T1 (192.168.2.3). The port is deliberately
# not in allowedTCPPorts, which would open it to the whole LAN; only these
# sources are accepted (T3's firewall is on, see firewall.nix).
_: let
  port = toString 7297;
  m1Lan = "192.168.2.7";
  t1Router = "192.168.2.3";
  # -I, not -A: nixos-fw already ends in its refuse rule when this runs.
  allow = iface: source: ''
    iptables -D nixos-fw -i ${iface} -p tcp -s ${source} --dport ${port} -j nixos-fw-accept || true
    iptables -I nixos-fw -i ${iface} -p tcp -s ${source} --dport ${port} -j nixos-fw-accept
  '';
in {
  networking.firewall.extraCommands = allow "enp2s0f0" m1Lan + allow "enp2s0f0" t1Router;
}
