_: {
  flake.openwrtConfigurations = {
    # OpenWrt/ImmortalWrt guest VM running on T1 (hosts/nixos/T1/router-vm.nix)
    # — not to be confused with the T1 NixOS host itself. See
    # flake/network/openwrt/openwrt-r1.nix for the nuci deploy wiring.
    R1 = import ./R1;
  };
}
