# Pairs with home/tty/_rex-lan.nix: Rex's anonymous listener is reachable
# only from M1, on the LAN (fixed lease 192.168.2.7 in
# hosts/openwrt/T1-T640/modules/network.nix) and over the tailnet
# (M1's node, 100.112.187.10). The firewall stays off by default
# (common/hosts/nixos/networking.nix); this only bites if it is turned on.
{config, ...}: let
  port = toString 7297;
  m1Lan = "192.168.2.7";
  m1Tailnet = "100.112.187.10";
  tailnet = config.services.tailscale.interfaceName;
  allow = iface: source: ''
    iptables -D nixos-fw -i ${iface} -p tcp --dport ${port} -j nixos-fw-accept || true
    iptables -A nixos-fw -i ${iface} -p tcp -s ${source} --dport ${port} -j nixos-fw-accept
  '';
in {
  networking.firewall.interfaces.enp2s0f0.allowedTCPPorts = [7297];
  networking.firewall.interfaces.${tailnet}.allowedTCPPorts = [7297];
  networking.firewall.extraCommands = allow "enp2s0f0" m1Lan + allow tailnet m1Tailnet;
}
