## Live wallpaper on every Windows host: the spinning ASCII Qezta logo.
## macOS and Sway play a newer loop (home/gui/wallpaper.nix).
##
## Replaces Lively. scoop cleanup is "none", so a host that already has Lively
## keeps it until `scoop uninstall lively`; both would draw behind the icons.
{
  self,
  pkgs,
  ...
}: {
  windot.veil = {
    enable = true;
    inherit (pkgs.callPackage (self + "/pkgs/custom/qezta-spin/package.nix") {}) video;
  };
}
