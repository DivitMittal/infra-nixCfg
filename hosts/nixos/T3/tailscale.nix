# Direct tailnet access to the cache without making T3 a subnet router.
# MagicDNS: resolved lets tailscaled scope tailnet names to tailscale0
# instead of rewriting /etc/resolv.conf.
{config, ...}: {
  services.resolved.enable = true;
  services.tailscale = {
    enable = true;
    extraSetFlags = ["--accept-dns=true" "--accept-routes=false"];
  };
  networking.networkmanager.unmanaged = ["interface-name:${config.services.tailscale.interfaceName}"];
}
