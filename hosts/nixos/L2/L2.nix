_: {
  boot.loader.grub.enable = true;
  networking.networkmanager.enable = true;
  # Lan Mouse peer listener (common/shared/lan-mouse.nix).
  networking.firewall.allowedUDPPorts = [4242];
}
