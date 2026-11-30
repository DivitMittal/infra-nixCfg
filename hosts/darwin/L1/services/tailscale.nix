# Headless tailscaled (open-source, utun-based) run by launchd, replacing the
# GUI app cask whose CLI hangs unless the app is open. Joining is one-time
# state kept in /var/lib/tailscale:
#   sudo tailscale up --accept-routes --accept-dns=false
# --accept-routes reaches the home LAN through T1's 192.168.2.0/24 route.
{pkgs, ...}: {
  services.tailscale = {
    enable = true;
    package = pkgs.tailscale;
  };
}
