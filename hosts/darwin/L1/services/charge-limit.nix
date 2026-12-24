# Battery charge limit through the SMC's own BCLM key ("battery charge level
# max"), which Intel MacBooks enforce in firmware. Replaces BattOpt (closed-source
# app, trial licence).
#
#   smc -k BCLM -r              # current limit
#   sudo smc -k BCLM -w 64      # charge to 100% until the next run (hex 64 = 100)
#
# Set at boot and hourly, in case an SMC reset or macOS puts it back to 100.
# "Optimized Battery Charging" should be off, or macOS may override the limit.
#
# ASL1 imports this directory too, and Apple Silicon has no BCLM key: use the
# charge limit in System Settings there (macOS 26.4+).
{
  lib,
  pkgs,
  hostPlatform,
  ...
}: let
  limit = 80; # percent
in {
  launchd.daemons.charge-limit = lib.mkIf hostPlatform.isx86_64 {
    script = ''
      exec ${lib.getExe pkgs.customDarwin.smc} -k BCLM -w ${lib.fixedWidthString 2 "0" (lib.toHexString limit)}
    '';
    serviceConfig = {
      RunAtLoad = true;
      StartInterval = 3600;
      StandardErrorPath = "/var/log/charge-limit.log";
    };
  };
}
