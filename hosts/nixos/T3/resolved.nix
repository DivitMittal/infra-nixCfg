# systemd-resolved for LAN DNS. T3 left the tailnet: remote clients reach it
# through T1's 192.168.2.0/24 subnet route, and `.lan` names resolve over the
# tailnet via split DNS to the router (network/tailscale/personal.nix).
_: {
  services.resolved.enable = true;
}
