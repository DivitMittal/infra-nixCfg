# Android managed configurations (application restrictions), written to
# /data/system/users/0/res_<package>.xml over adb + root by
# ./lib/restrictions.py. Without an MDM, this is how apps that read
# UserManager.getApplicationRestrictions() get declarative settings.
# Chromium-based browsers (Titanium, Vanadium, Chrome) read it as enterprise
# policy: see chrome://policy on the phone. Lists/attrsets become JSON strings.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.extensions.managedConfig;
  inherit (config.extensions) prefix;
  shared = ./lib;
  keyboardShared = ./keyboard;
  manifest = pkgs.writeText "${prefix}-managed-config.json" (builtins.toJSON cfg.apps);
in {
  options.extensions.managedConfig = {
    apps = mkOption {
      type = types.attrsOf (types.attrsOf (types.oneOf [types.bool types.int types.str (types.listOf types.anything) (types.attrsOf types.anything)]));
      default = {};
      example = {
        "io.github.jqssun.helium" = {
          MetricsReportingEnabled = false;
          URLBlocklist = ["example.com"];
        };
      };
      description = "Per-package restriction bundles. A listed package's file is replaced exactly.";
    };
    identity = mkOption {
      type = types.attrsOf types.str;
      default = config.extensions.identity;
      defaultText = lib.literalExpression "config.extensions.identity";
      description = "getprop values the connected device must report.";
    };
  };

  config = lib.mkIf (cfg.apps != {}) {
    extensions.packages."${prefix}-managed-config" = pkgs.writeShellApplication {
      name = "${prefix}-managed-config";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboardShared}:${shared}
        exec python3 -B ${shared}/restrictions.py --manifest ${manifest} \
          ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--identity ${lib.escapeShellArg "${k}=${v}"}") cfg.identity)} "$@"
      '';
    };

    extensions.checks."${prefix}-managed-config" =
      pkgs.runCommand "${prefix}-managed-config-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${keyboardShared}:${shared}
        python3 -B -m unittest discover -s ${shared} -p test_restrictions.py
        python3 -B ${shared}/restrictions.py --manifest ${manifest} --check-manifest
        touch "$out"
      '';
  };
}
