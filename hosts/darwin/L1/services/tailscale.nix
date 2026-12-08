# Headless tailscaled (open-source, utun-based) run by launchd, replacing the
# GUI app cask whose CLI hangs unless the app is open. Joining is one-time
# state kept in /var/lib/tailscale:
#   tailscale login --accept-routes --accept-dns
# --accept-routes reaches the home LAN through T1's 192.168.2.0/24 route.
# --accept-dns enables MagicDNS (<host>.tail631d03.ts.net + short names) via
# a scoped /etc/resolver entry; other lookups keep using the system resolver.
{pkgs, ...}: {
  services.tailscale = {
    enable = true;
    package = pkgs.tailscale;
  };
}
