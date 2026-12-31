{
  pkgs,
  hostPlatform,
  lib,
  config,
  ...
}: let
  cfg = config.programs.vpn;
  # Mullvad VPN is unused for now (see home/gui/vpn.nix).
  # Homebrew's mullvad-vpn cask ships the `mullvad` CLI binary inside the .app
  # bundle (no separate formula/cask). Wrap it so `mullvad` resolves on $PATH
  # for terminal use, mirroring the soffice wrapper in home/gui/office.nix.
  # mullvadCliWrapper = pkgs.writeShellScriptBin "mullvad" ''
  #   exec "${pkgs.brewCasks.mullvad-vpn}/Applications/Mullvad VPN.app/Contents/Resources/mullvad" "$@"
  # '';
  # Tailscale's darwin CLI comes from nix-darwin's services.tailscale.
in {
  options.programs.vpn = {
    # mullvadPackage = lib.mkPackageOption pkgs "mullvad" {
    #   extraDescription = "The desktop layer selects its GUI package, which also provides the CLI.";
    # };
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Install VPN CLI tooling (tailscale; mullvad is commented out for now).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = lib.lists.optionals hostPlatform.isLinux [
      # cfg.mullvadPackage
      pkgs.tailscale
    ];
    # ++ lib.lists.optionals hostPlatform.isDarwin [mullvadCliWrapper];
  };
}
