_: {
  flake.openwrtConfigurations = {
    # OpenWrt/ImmortalWrt guest VM running on T1 (hosts/nixos/T1/router-vm.nix)
    # — not to be confused with the T1 NixOS host itself. See
    # flake/network/openwrt/openwrt-r1.nix for the nuci deploy wiring.
    R1 = import ./R1;
    # Retired GX Titanium T2122A (EN7528 OpenWrt port, slave bank), repurposed as a
    # LAN-only dumb AP + switch. Kept for future use; not currently deployed.
    # See flake/network/openwrt/openwrt-r0.nix.
    R0 = import ./R0;
  };
}
