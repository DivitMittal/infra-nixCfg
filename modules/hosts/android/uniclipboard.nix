# UniClipboard / Unic (app.uniclipboard.android): sync switches and telemetry,
# applied over adb + root by ./lib/uniclipboard.py.
#
# Settings are merged into shared_prefs/unic.background-sync.xml (keys seen at
# 3.6.0). Joining the clipboard space is not declarative: it is a key exchange
# (`unic device add` on a desk host, then "Pairing code" in the app).
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.uniclipboard;
  inherit (config.extensions) prefix;
  shared = ./lib;
  # deploy (keyboard) and prefs (lib) moved to nix-android-extensions with the other modules.
  keyboardShared = config.extensions.shared.keyboard;
  sharedLib = config.extensions.shared.lib;
  manifest = pkgs.writeText "${prefix}-uniclipboard.json" (builtins.toJSON {
    inherit (cfg) package settings telemetry;
  });
in {
  options.extensions.uniclipboard = {
    enable = mkEnableOption "declarative UniClipboard setup";
    package = mkOption {
      type = types.str;
      default = "app.uniclipboard.android";
      description = "Android package name.";
    };
    settings = mkOption {
      type = types.attrsOf (types.oneOf [types.bool types.str]);
      default = {};
      example = {
        device_name = "M1";
        auto_apply_received = true;
      };
      description = ''
        unic.background-sync.xml keys: `device_name` (shown to peers),
        `enabled` (background sync), `automatic_capture` (auto-send copied),
        `auto_apply_received` (auto-copy received).
      '';
    };
    telemetry = mkOption {
      type = types.nullOr types.bool;
      default = false;
      description = "Anonymous usage data opt-in; null leaves it to the app.";
    };
    identity = mkOption {
      type = types.attrsOf types.str;
      default = {};
      description = "getprop values the connected device must report.";
    };
  };

  config = mkIf cfg.enable {
    android.permissions.${cfg.package}.grant = ["android.permission.POST_NOTIFICATIONS"];
    android.batteryOptimization.exempt = [cfg.package];

    extensions.packages."${prefix}-uniclipboard" = pkgs.writeShellApplication {
      name = "${prefix}-uniclipboard";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboardShared}:${sharedLib}:${shared}
        exec python3 -B ${shared}/uniclipboard.py --manifest ${manifest} \
          ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--identity ${lib.escapeShellArg "${k}=${v}"}") cfg.identity)} "$@"
      '';
    };

    extensions.checks."${prefix}-uniclipboard" =
      pkgs.runCommand "${prefix}-uniclipboard-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${keyboardShared}:${sharedLib}:${shared}
        python3 -B -m unittest discover -s ${shared} -p test_uniclipboard.py
        python3 -B ${shared}/uniclipboard.py --manifest ${manifest} --check-manifest
        touch "$out"
      '';
  };
}
