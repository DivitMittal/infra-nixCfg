# EnforceDoze (com.akylas.enforcedoze): its switches and the Android Doze
# allowlist, applied over adb + root by ./lib/enforcedoze.py.
#
# The in-app whitelist is `dumpsys deviceidle whitelist`, not a private file.
# `allow` is additive. Settings are merged into the default SharedPreferences
# file and limited to the keys in prefs.xml at the pinned 1.10.2 tag.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.enforcedoze;
  inherit (config.extensions) prefix;
  shared = ./lib;
  keyboardShared = ./keyboard;
  settingType = types.oneOf [types.bool types.int types.str];
  manifest = pkgs.writeText "${prefix}-enforcedoze.json" (builtins.toJSON {
    inherit (cfg) package allow settings;
  });
in {
  options.extensions.enforcedoze = {
    enable = mkEnableOption "declarative EnforceDoze setup";
    package = mkOption {
      type = types.str;
      default = "com.akylas.enforcedoze";
      description = "Android package name.";
    };
    allow = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["com.tailscale.ipn" "com.termux.launcher.nix"];
      description = ''
        Packages added to Android's Doze allowlist (`dumpsys deviceidle whitelist`).
        Packages already there, including ones added in the app, are kept.
      '';
    };
    settings = mkOption {
      type = types.attrsOf settingType;
      default = {};
      example = {
        executionMode = "root";
        dozeEnterDelay = 0;
        turnOffWiFiInDoze = false;
      };
      description = "EnforceDoze SharedPreferences (keys from the app's prefs.xml).";
    };
    identity = mkOption {
      type = types.attrsOf types.str;
      default = config.extensions.identity;
      defaultText = lib.literalExpression "config.extensions.identity";
      description = "getprop values the connected device must report.";
    };
  };

  config = mkIf cfg.enable {
    android.permissions.${cfg.package}.grant = [
      "android.permission.DUMP"
      "android.permission.WRITE_SECURE_SETTINGS"
      "android.permission.READ_LOGS"
    ];
    android.batteryOptimization.exempt = [cfg.package];

    extensions.packages."${prefix}-enforcedoze" = pkgs.writeShellApplication {
      name = "${prefix}-enforcedoze";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboardShared}:${shared}
        exec python3 -B ${shared}/enforcedoze.py --manifest ${manifest} \
          ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--identity ${lib.escapeShellArg "${k}=${v}"}") cfg.identity)} "$@"
      '';
    };

    extensions.checks."${prefix}-enforcedoze" =
      pkgs.runCommand "${prefix}-enforcedoze-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${keyboardShared}:${shared}
        python3 -B -m unittest discover -s ${shared} -p test_enforcedoze.py
        python3 -B ${shared}/enforcedoze.py --manifest ${manifest} --check-manifest
        touch "$out"
      '';
  };
}
