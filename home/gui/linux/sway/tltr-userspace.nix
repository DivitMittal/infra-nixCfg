# TLTR-userspace Sway layer: F16 Window mode, F17 Pointer mode, Hyper launchers,
# and migrated desktop/hardware keybindings (wired to the tools configured in
# sibling modules under home/gui/linux/sway/).
{
  inputs,
  pkgs,
  ...
}: let
  grim = "${pkgs.grim}/bin/grim";
  slurp = "${pkgs.slurp}/bin/slurp";
  satty = "${pkgs.satty}/bin/satty";
  wlcopy = "${pkgs.wl-clipboard}/bin/wl-copy";
in {
  imports = [inputs.TLTR-userspace.homeManagerModules.sway];

  programs.tltr-userspace.sway = {
    enable = true;

    desktopBinds = {
      easyfocusCmd = "${pkgs.sway-easyfocus}/bin/sway-easyfocus";
      quakeTermCmd = "quake-term-toggle";
      clipboardCmd = "vicinae deeplink vicinae://extensions/vicinae/clipboard/history";
      lockCmd = "${pkgs.swaylock}/bin/swaylock -f";
      screenshotRegionCmd = ''${grim} -g "$(${slurp})" - | ${satty} --filename -'';
      screenshotFullCmd = "${grim} - | ${wlcopy}";
      inherit (pkgs) playerctl;
      osdClient = "${pkgs.swayosd}/bin/swayosd-client";
    };
  };
}
