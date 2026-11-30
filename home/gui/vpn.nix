{
  pkgs,
  hostPlatform,
  lib,
  ...
}: {
  # The GUI package already supplies mullvad and mullvad-daemon. Selecting it
  # for CLI use avoids merging two independently versioned implementations.
  programs.vpn.mullvadPackage = lib.mkIf hostPlatform.isLinux pkgs.mullvad-vpn;
  # Tailscale on darwin is the nix-darwin tailscaled daemon, not the GUI app.
  home.packages =
    [
      (
        if hostPlatform.isDarwin
        then pkgs.brewCasks.mullvad-vpn
        else pkgs.mullvad-vpn
      )
    ]
    ++ lib.optionals hostPlatform.isLinux [pkgs.tailscale];

  homebrew.casks = lib.optionals hostPlatform.isDarwin ["cloudflare-warp"];
}
