# Pairs with home/tty/_rex-lan.nix: Rex's anonymous LAN listener is reachable
# only from M1 (fixed lease 192.168.2.7 in hosts/openwrt/T1-T640/modules/network.nix).
_: let
  port = "7297";
  m1 = "192.168.2.7";
in {
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -i enp2s0f0 -p tcp -s ${m1} --dport ${port} -j nixos-fw-accept
  '';
  networking.firewall.extraStopCommands = ''
    iptables -D nixos-fw -i enp2s0f0 -p tcp -s ${m1} --dport ${port} -j nixos-fw-accept 2>/dev/null || true
  '';
}
