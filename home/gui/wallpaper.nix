# Live wallpaper: the spinning ASCII Qezta logo, on macOS and Sway.
# L2's Windows boot plays the same loop with Veil (common/hosts/win/wallpaper.nix).
{
  lib,
  hostPlatform,
  ...
}: {
  # Freezes on battery, and when nothing shows the desktop.
  services.qezta-wall.enable = true;

  # qezta-wall leaves the black around the logo to Sway; swaybg would sit on
  # the same layer and can cover it.
  stylix.targets = lib.optionalAttrs hostPlatform.isLinux {
    sway.useWallpaper = false;
  };
}
