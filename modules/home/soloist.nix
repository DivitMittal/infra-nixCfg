{
  pkgs,
  lib,
  config,
  ...
}: let
  inherit (lib) mkIf mkOption mkEnableOption mkPackageOption types;
  cfg = config.services.soloist;

  dataDir =
    if pkgs.stdenv.hostPlatform.isDarwin
    then "${config.home.homeDirectory}/Library/Application Support/soloist"
    else "${config.xdg.dataHome}/soloist";

  # Feed the key through `setup-api-key` (stdin) instead of `--api-key`, so it
  # never shows up in the process list. Soloist then reads the stored key.
  launcher = pkgs.writeShellScript "soloist-launcher" ''
    set -eu
    ${lib.optionalString (cfg.apiKeyFile != null) ''
      if [ -r ${lib.escapeShellArg cfg.apiKeyFile} ]; then
        ${lib.getExe cfg.package} setup-api-key --data-dir ${lib.escapeShellArg dataDir} \
          < ${lib.escapeShellArg cfg.apiKeyFile} >/dev/null
      fi
    ''}
    exec ${lib.getExe cfg.package} \
      --device-name ${lib.escapeShellArg cfg.deviceName} \
      --data-dir ${lib.escapeShellArg dataDir} \
      ${lib.escapeShellArgs cfg.extraArgs}
  '';
in {
  options.services.soloist = {
    enable = mkEnableOption "Spotify Soloist, Spotify's official headless Connect receiver";
    package = mkPackageOption pkgs "soloist" {
      default = ["customDarwin" "soloist-bin"];
    };
    deviceName = mkOption {
      type = types.str;
      default = "Soloist";
      description = "Spotify Connect device name.";
    };
    apiKeyFile = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        File containing the Soloist API key (spotify developer dashboard,
        /dashboard/soloist). Stored via `soloist setup-api-key` on each start.
      '';
    };
    extraArgs = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["--initial-volume" "60" "--ws" "127.0.0.1:9090"];
      description = "Extra command-line arguments.";
    };
  };

  config = mkIf cfg.enable {
    home.packages = [cfg.package];

    launchd.agents.soloist = mkIf pkgs.stdenv.hostPlatform.isDarwin {
      enable = true;
      config = {
        ProgramArguments = ["${launcher}"];
        RunAtLoad = true;
        # Exit 10 = build expired; don't hot-loop on it.
        KeepAlive.SuccessfulExit = false;
        ThrottleInterval = 30;
        ProcessType = "Interactive";
        StandardOutPath = "${config.xdg.cacheHome}/soloist.log";
        StandardErrorPath = "${config.xdg.cacheHome}/soloist.err.log";
      };
    };
  };
}
