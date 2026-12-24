# Desktop utilities: screenshots, clipboard history (via Vicinae), brightness, media
# keys, screen recording, and the PolicyKit agent package. Keybinds wire them into Sway.
{
  pkgs,
  lib,
  ...
}: let
  mod = "Mod4";
  grim = "${pkgs.grim}/bin/grim";
  slurp = "${pkgs.slurp}/bin/slurp";
  satty = "${pkgs.satty}/bin/satty";
  wlcopy = "${pkgs.wl-clipboard}/bin/wl-copy";
  playerctl = "${pkgs.playerctl}/bin/playerctl";
in {
  home.packages = [
    pkgs.grim
    pkgs.slurp
    pkgs.satty
    pkgs.wl-clipboard
    pkgs.brightnessctl
    pkgs.playerctl
    pkgs.wf-recorder
    pkgs.lxqt.lxqt-policykit
  ];

  wayland.windowManager.sway.config.keybindings = lib.mkOptionDefault {
    # Region screenshot → satty for annotation.
    "Print" = ''exec ${grim} -g "$(${slurp})" - | ${satty} --filename -'';
    # Full screenshot → clipboard.
    "Shift+Print" = "exec ${grim} - | ${wlcopy}";
    # Clipboard history picker (Vicinae).
    "${mod}+v" = "exec vicinae deeplink vicinae://extensions/vicinae/clipboard/history";

    # Media keys.
    "XF86AudioPlay" = "exec ${playerctl} play-pause";
    "XF86AudioNext" = "exec ${playerctl} next";
    "XF86AudioPrev" = "exec ${playerctl} previous";
    "XF86AudioStop" = "exec ${playerctl} stop";
  };
}
