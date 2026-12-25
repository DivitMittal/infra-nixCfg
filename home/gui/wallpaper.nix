# Live wallpaper: the spinning ASCII Qezta logo, on macOS and Sway.
# L2's Windows boot plays the same loop with Veil (common/hosts/win/wallpaper.nix).
{
  lib,
  pkgs,
  ...
}: {
  services.asciiwall = {
    enable = true;
    settings = {
      wallpaper = "${pkgs.custom.qezta-spin}";
      # Plain letters on black: no cell fill, no bold.
      style = {
        background = 0.0;
        bold_above = 2.0;
      };
      # Freezes on the current frame. Sway never counts as covered behind
      # WezTerm (0.85 opacity), so there it is the loop's 10 fps that keeps it cheap.
      pause = {
        covered = true;
        battery = true;
      };
    };
  };

  # swaybg would sit on the same layer as asciiwall and can cover it.
  stylix.targets = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
    sway.useWallpaper = false;
  };
}
