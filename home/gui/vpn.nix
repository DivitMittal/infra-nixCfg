{
  pkgs,
  hostPlatform,
  lib,
  config,
  inputs,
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

  # Replaced by wgcf + wg-quick on L1; uncomment to go back to the GUI app.
  # homebrew.casks = lib.optionals hostPlatform.isDarwin ["cloudflare-warp"];

  # Cloudflare WARP on L1 is wgcf + wg-quick (hosts/darwin/L1/services/warp.nix),
  # not the cloudflare-warp cask. The host's wg-quick reads this decrypted key.
  age.secrets."warp/L1.wg-private" = lib.mkIf (config.hostSpec.hostName == "L1") {
    file = inputs.infra-nixCfg-secrets + "/secrets/network/L1-warp.wg-private.age";
  };
}
