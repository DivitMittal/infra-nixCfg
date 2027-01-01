# Live wallpaper: the ASCII Qezta logo with moving spikes, on macOS and Sway.
# L2's Windows boot still plays the older spinning one with Veil
# (common/hosts/win/wallpaper.nix).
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
