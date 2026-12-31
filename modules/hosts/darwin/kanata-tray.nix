{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  cfg = config.services.kanata-tray;
  karabinerDaemon = "/Library/Application\\ Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon";
  user = config.system.primaryUser;
  # sudo runs this store path as root. The environment is baked in so the
  # sudoers rule needs no SETENV and the caller cannot inject variables.
  launcher = pkgs.writeShellScript "kanata-tray-root" ''
    ${lib.concatStrings (lib.mapAttrsToList (n: v: "export ${n}=${lib.escapeShellArg v}\n") cfg.environment)}exec ${cfg.package}/bin/kanata-tray
  '';
in {
  options = let
    inherit (lib) mkEnableOption mkPackageOption types mkOption;
  in {
    services.kanata-tray = {
      enable = mkEnableOption "kanata-tray";
      package = mkPackageOption pkgs "kanata-tray" {nullable = true;};
      environment = mkOption {
        type = types.attrsOf types.str;
        default = {};
        example = lib.literalExpression ''
          {
            ENV_VAR1 = "value1";
          }
        '';
        description = "Environment variables to be set for kanata-tray & kanata";
      };
    };
  };

  config = mkIf cfg.enable {
    launchd.user.agents.kanata-tray = {
      command = "/usr/bin/sudo -n ${launcher}";
      serviceConfig = {
        RunAtLoad = true;
        KeepAlive = {
          Crashed = true;
          SuccessfulExit = false;
        };
        Nice = -19;
      };
    };

    # Root daemon instead of a user agent plus sudo, so no sudoers rule.
    launchd.daemons.karabiner-daemon = {
      command = karabinerDaemon;
      serviceConfig = {
        RunAtLoad = true;
        KeepAlive = {
          Crashed = true;
          SuccessfulExit = false;
        };
        Nice = -19;
      };
    };

    environment.etc."sudoers.d/kanata-tray".source = pkgs.runCommand "sudoers-kanata-tray" {} ''
      cat <<EOF >"$out"
      ${user} ALL=(root) NOPASSWD: ${launcher} ""
      EOF
    '';
  };
}
