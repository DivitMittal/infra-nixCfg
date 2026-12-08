# Pairs with home/tty/_rex-lan.nix: Rex's anonymous listener is reachable
# only from M1 on the LAN (fixed lease 192.168.2.7 in
# hosts/openwrt/T1-T640/modules/network.nix). Over the tailnet M1 arrives via
# T1's subnet route, which SNATs to T1 (192.168.2.3). The firewall stays off by
# default (common/hosts/nixos/networking.nix); this only bites if it is on.
_: let
  port = toString 7297;
  m1Lan = "192.168.2.7";
  t1Router = "192.168.2.3";
  allow = iface: source: ''
    iptables -D nixos-fw -i ${iface} -p tcp -s ${source} --dport ${port} -j nixos-fw-accept || true
    iptables -A nixos-fw -i ${iface} -p tcp -s ${source} --dport ${port} -j nixos-fw-accept
  '';
in {
  networking.firewall.interfaces.enp2s0f0.allowedTCPPorts = [7297];
  networking.firewall.extraCommands = allow "enp2s0f0" m1Lan + allow "enp2s0f0" t1Router;
}
