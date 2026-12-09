# Headless tailscaled for L2's Windows boot, replacing the Tailscale GUI
# that scoop installed on Windows (commented out in hosts/win/L2/main.nix).
# Same pattern as hosts/darwin/L1/services/tailscale.nix. Joining is one-time
# state kept in /var/lib/tailscale, run inside the distro:
#   tailscale login --accept-routes --accept-dns
# --accept-routes reaches the home LAN through T1's 192.168.2.0/24 route.
# --accept-dns enables MagicDNS inside WSL; Windows itself keeps its own
# resolver, so *.ts.net names resolve from the distro, not from Windows.
{
  services.tailscale = {
    enable = true;
    extraSetFlags = [
      "--accept-routes=true"
      "--accept-dns=true"
    ];
  };
}
