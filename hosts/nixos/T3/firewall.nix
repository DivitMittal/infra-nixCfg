# T3 serves the LAN, so its host firewall is on (the common NixOS layer turns
# it off). Every service file declares its own ports; the ones without a home
# elsewhere are listed here. Remote clients arrive on enp2s0f0 through T1's
# subnet route.
{lib, ...}: {
  networking.firewall = {
    enable = lib.mkForce true;
    interfaces.enp2s0f0.allowedTCPPorts = [
      8080 # attic binary cache (hosts/nixos/T3/attic.nix)
      9100 # node exporter, scraped by MON1
    ];
  };
}
