# qezta-wall: plays a pre-rendered character loop as the wallpaper. launchd
# agent on macOS, systemd user service on Sway (wlr-layer-shell).
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption mkPackageOption types;
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  cfg = config.services.qezta-wall;
in {
  options.services.qezta-wall = {
    enable = mkEnableOption "qezta-wall, a minimal character-loop wallpaper";
    package = mkPackageOption pkgs "qezta-wall" {default = ["custom" "qezta-wall"];};
    loop = mkOption {
      type = types.path;
      default = "${pkgs.custom.qezta-ascii}/wall.qwl";
      defaultText = lib.literalExpression ''"''${pkgs.custom.qezta-ascii}/wall.qwl"'';
      description = "The {file}`.qwl` loop to play.";
    };
    still = mkOption {
      type = types.path;
      default = "${pkgs.custom.qezta-ascii}/wall.png";
      defaultText = lib.literalExpression ''"''${pkgs.custom.qezta-ascii}/wall.png"'';
      description = ''
        A picture of the loop, for what shows a still instead of the player. On
        macOS it becomes the desktop picture, which the lock screen uses too.
      '';
    };
  };

  config = mkIf cfg.enable {
    launchd.agents.qezta-wall = mkIf isDarwin {
      enable = true;
      config = {
        ProgramArguments = ["${lib.getExe cfg.package}" "${cfg.loop}" "${cfg.still}"];
        RunAtLoad = true;
        KeepAlive.SuccessfulExit = false;
        ThrottleInterval = 30;
        ProcessType = "Interactive"; # launchd throttles the timer of any other type
        StandardErrorPath = "${config.xdg.cacheHome}/qezta-wall.log";
      };
    };

    systemd.user.services.qezta-wall = mkIf isLinux {
      Unit = {
        Description = "Character-loop wallpaper";
        PartOf = ["graphical-session.target"];
        After = ["graphical-session.target"];
      };
      Service = {
        ExecStart = "${lib.getExe cfg.package} ${cfg.loop}";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = ["sway-session.target"];
    };
  };
}
