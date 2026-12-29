{
  pkgs,
  hostPlatform,
  lib,
  ...
}: {
  # Mullvad VPN is unused for now. To bring it back, uncomment here and in
  # home/tty/network/vpn.nix.
  # The GUI package already supplies mullvad and mullvad-daemon. Selecting it
  # for CLI use avoids merging two independently versioned implementations.
  # programs.vpn.mullvadPackage = lib.mkIf hostPlatform.isLinux pkgs.mullvad-vpn;
  # Tailscale on darwin is the nix-darwin tailscaled daemon, not the GUI app.
  home.packages =
    # [
    #   (
    #     if hostPlatform.isDarwin
    #     then pkgs.brewCasks.mullvad-vpn
    #     else pkgs.mullvad-vpn
    #   )
    # ]
    # ++
    lib.optionals hostPlatform.isLinux [pkgs.tailscale];

  # Replaced by wgcf + wg-quick on L1; uncomment to go back to the GUI app.
  # homebrew.casks = lib.optionals hostPlatform.isDarwin ["cloudflare-warp"];

  # Cloudflare WARP on L1 is wgcf + wg-quick (hosts/darwin/L1/services/warp.nix),
  # not the cloudflare-warp cask. Its key is a root-owned system agenix secret
  # there, so same-user processes can't read it.
}
