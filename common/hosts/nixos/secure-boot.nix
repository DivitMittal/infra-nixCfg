## Secure Boot via lanzaboote (opt-in per host)
# Bootstrap on the target host (once, before enabling):
#   1. nix run nixpkgs#sbctl -- create-keys        # writes /var/lib/sbctl
#   2. set `boot.secureBoot.enable = true;` and rebuild
#   3. sbctl verify                                 # all EFI files signed?
#   4. firmware: clear keys / enter Setup Mode, then
#      sbctl enroll-keys --microsoft                # keep MS keys for option ROMs
#   5. reboot, enable Secure Boot, check with `bootctl status`
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.boot.secureBoot;
in {
  options.boot.secureBoot = {
    enable = lib.mkEnableOption "UEFI Secure Boot through lanzaboote (replaces systemd-boot)";
    pkiBundle = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/sbctl";
      description = "Directory holding the sbctl Secure Boot keys.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !config.boot.loader.grub.enable;
        message = "boot.secureBoot requires a UEFI systemd-boot host, not GRUB.";
      }
    ];

    # lanzaboote takes over the systemd-boot install step.
    boot.loader.systemd-boot.enable = lib.mkForce false;
    boot.lanzaboote = {
      enable = true;
      inherit (cfg) pkiBundle;
    };

    environment.systemPackages = [pkgs.sbctl];
  };
}
