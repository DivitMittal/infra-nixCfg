# T3 serves the LAN; the common NixOS layer enables the firewall by default.
# Every service file declares its own ports; the ones without a home elsewhere
# are listed here (9100 lives in _homelab/wired-link.nix). Remote clients
# arrive on enp2s0f0 through T1's subnet route.
_: {
  networking.firewall = {
    interfaces.enp2s0f0.allowedTCPPorts = [
      8080 # attic binary cache (hosts/nixos/T3/attic.nix)
    ];
  };
}
