# Allow Hammerspoon's thermals.lua menubar menu to switch L1's fans between
# macOS auto control and fixed RPM presets without prompting for a password.
# MacBookPro16,1 (T2 Intel) uses F0Md/F1Md (ui8: 00=auto, 01=forced) and
# little-endian IEEE-754 float32 targets on F0Tg/F1Tg (not legacy FS!/fpe2):
#   Fan 0: 1836..5616 RPM  (Quiet=1836, Medium=3726, High=4671, Max=5616)
#   Fan 1: 1700..5200 RPM  (Quiet=1700, Medium=3450, High=4325, Max=5200)
# Pinned to exact arguments on the immutable nix-store `smc` binary so no
# arbitrary SMC keys can be written passwordlessly.
# Gated to L1 because ASL1 imports hosts/darwin/L1/services too.
{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}: let
  smcBin = lib.getExe pkgs.customDarwin.smc;
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1" && hostPlatform.isx86_64) {
    environment.etc."sudoers.d/smc-fans".text = ''
      %admin ALL=(root) NOPASSWD: \
        ${smcBin} -k F0Md -w 00, \
        ${smcBin} -k F1Md -w 00, \
        ${smcBin} -k F0Md -w 01, \
        ${smcBin} -k F1Md -w 01, \
        ${smcBin} -k F0Tg -w 0080e544, \
        ${smcBin} -k F1Tg -w 0080d444, \
        ${smcBin} -k F0Tg -w 00e06845, \
        ${smcBin} -k F1Tg -w 00a05745, \
        ${smcBin} -k F0Tg -w 00f89145, \
        ${smcBin} -k F1Tg -w 00288745, \
        ${smcBin} -k F0Tg -w 0080af45, \
        ${smcBin} -k F1Tg -w 0080a245
    '';
  };
}
