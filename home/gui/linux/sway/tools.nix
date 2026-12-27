# Desktop utilities: screenshots, clipboard history (via Vicinae), brightness, media
# keys, screen recording, and the PolicyKit agent package (keybinds in tltr-userspace.nix).
{pkgs, ...}: {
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
}
