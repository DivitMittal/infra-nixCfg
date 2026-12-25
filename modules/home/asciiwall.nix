# asciiwall: animated ASCII wallpaper daemon. launchd agent on macOS, systemd
# user service on Sway (wlr-layer-shell).
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption mkPackageOption;
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  cfg = config.services.asciiwall;

  toml = pkgs.formats.toml {};
  configFile = toml.generate "asciiwall.toml" cfg.settings;
in {
  options.services.asciiwall = {
    enable = mkEnableOption "asciiwall, an animated ASCII wallpaper";
    package = mkPackageOption pkgs "asciiwall" {default = ["custom" "asciiwall"];};
    settings = mkOption {
      inherit (toml) type;
      default = {};
      example = lib.literalExpression ''{wallpaper = "''${pkgs.custom.qezta-spin}"; fps = 10;}'';
      description = "Contents of {file}`$XDG_CONFIG_HOME/asciiwall/config.toml`.";
    };
  };

  config = mkIf cfg.enable {
    home.packages = [cfg.package];
    xdg.configFile."asciiwall/config.toml".source = configFile;

    # asciiwall reloads on the config's mtime, which never changes in the
    # store, so both units name the file and restart when it does.
    launchd.agents.asciiwall = mkIf isDarwin {
      enable = true;
      config = {
        ProgramArguments = ["${lib.getExe cfg.package}" "daemon"];
        EnvironmentVariables = {
          XDG_CONFIG_HOME = config.xdg.configHome;
          ASCIIWALL_CONFIG_STORE_PATH = "${configFile}";
        };
        RunAtLoad = true;
        KeepAlive.SuccessfulExit = false;
        ThrottleInterval = 30;
        # launchd throttles the CPU of any other type.
        ProcessType = "Interactive";
        StandardOutPath = "${config.xdg.cacheHome}/asciiwall.log";
        StandardErrorPath = "${config.xdg.cacheHome}/asciiwall.err.log";
      };
    };

    systemd.user.services.asciiwall = mkIf isLinux {
      Unit = {
        Description = "Animated ASCII wallpaper";
        PartOf = ["graphical-session.target"];
        After = ["graphical-session.target"];
        X-Restart-Triggers = ["${configFile}"];
      };
      Service = {
        ExecStart = "${lib.getExe cfg.package} daemon";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = ["sway-session.target"];
    };
  };
}
