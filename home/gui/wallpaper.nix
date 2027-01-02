# Live wallpaper: the ASCII Qezta logo with moving spikes, on macOS and Sway.
# L2's Windows boot still plays the older spinning one with Veil
# (common/hosts/win/wallpaper.nix).
{
  config,
  lib,
  hostPlatform,
  ...
}: {
  # Freezes on battery, and when nothing shows the desktop. On macOS it also sets
  # the desktop picture, which the lock screen shows.
  services.qezta-wall.enable = true;

  # Same still for what Stylix gives a wallpaper, such as swaylock.
  stylix.image = lib.mkForce config.services.qezta-wall.still;

  # qezta-wall leaves the black around the logo to Sway; swaybg would sit on
  # the same layer and can cover it.
  stylix.targets = lib.optionalAttrs hostPlatform.isLinux {
    sway.useWallpaper = false;
  };
}
