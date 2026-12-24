# Window focus jump: sway-easyfocus.
# App launching is handled by Vicinae (Mod+d via config.menu in sway.nix).
{
  pkgs,
  lib,
  ...
}: let
  mod = "Mod4";
in {
  programs.sway-easyfocus.enable = true;

  wayland.windowManager.sway.config.keybindings = lib.mkOptionDefault {
    "${mod}+a" = "exec ${pkgs.sway-easyfocus}/bin/sway-easyfocus";
  };
}
