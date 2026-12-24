# Battery charge limit through the SMC's own BCLM key ("battery charge level
# max") on Intel MacBooks. Replaces BattOpt (closed-source app, trial licence).
#
#   smc -k BCLM -r              # current limit
#   sudo smc -k BCLM -w 64      # charge to 100% until the next hts (hex 64 = 100)
#
# The SMC holds the value itself, so there is no service: every `hts` sets it.
# If an SMC reset or macOS update clears it, run hts again.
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
  system.activationScripts.postActivation.text = lib.mkIf hostPlatform.isx86_64 ''
    echo ">> battery: limiting charge to ${toString limit}%..."
    ${lib.getExe pkgs.customDarwin.smc} -k BCLM -w ${lib.fixedWidthString 2 "0" (lib.toHexString limit)} \
      || echo "warning: could not set the battery charge limit" >&2
  '';
}
