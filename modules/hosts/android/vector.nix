# Vector (LSPosed) module switches, merged into each module's SharedPreferences
# over adb + root by ./lib/vectorprefs.py.
#
# `module` picks a store the reconciler knows (package and prefs file, pinned to
# the installed build). Only the keys declared in `settings` are written. Keys
# left out are not touched, and keys the app wrote on its own are kept.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.vector;
  inherit (config.extensions) prefix;
  shared = ./lib;
  keyboardShared = ./keyboard;
  # Package and prefs file per module. Allowed keys live in lib/vectorprefs.py,
  # and the check below rejects a key that store does not list.
  stores = {
    waenhancer = {
      package = "com.wmods.wppenhacer";
      file = "com.wmods.wppenhacer_preferences.xml";
    };
    instaeclipse = {
      package = "ps.reso.instaeclipse";
      file = "instaeclipse_prefs.xml";
    };
    # Not a SharedPreferences file. XposedInit reads getRemotePreferences("features"),
    # which Vector keeps as Java-serialized rows in modules_config.db.
    telgami = {
      package = "com.aoya.telegami";
      file = "vector:features";
    };
  };
  manifestFor = name: declared:
    pkgs.writeText "${prefix}-vector-${name}.json" (builtins.toJSON {
      inherit (stores.${name}) package file;
      inherit (declared) settings;
    });
  manifests =
    lib.mapAttrs (name: declared: manifestFor name declared) cfg.modules;
in {
  options.extensions.vector = {
    enable = mkEnableOption "declarative Vector module settings";
    modules = mkOption {
      type = types.attrsOf (types.submodule {
        options.settings = mkOption {
          type = types.attrsOf types.bool;
          default = {};
          description = "Switches merged over the store's defaults. Keys must exist in that store.";
        };
      });
      default = {};
      description = "Vector modules to reconcile, by the name known to lib/vectorprefs.py.";
    };
    identity = mkOption {
      type = types.attrsOf types.str;
      default = config.extensions.identity;
      defaultText = lib.literalExpression "config.extensions.identity";
      description = "getprop values the connected device must report.";
    };
  };

  config = mkIf cfg.enable {
    extensions.packages."${prefix}-vector" = pkgs.writeShellApplication {
      name = "${prefix}-vector";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboardShared}:${shared}
        status=0
        ${lib.concatStringsSep "\n" (lib.mapAttrsToList (_name: manifest: ''
            python3 -B ${shared}/vectorprefs.py --manifest ${manifest} \
              ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--identity ${lib.escapeShellArg "${k}=${v}"}") cfg.identity)} "$@" \
              || status=$?
          '')
          manifests)}
        exit "$status"
      '';
    };

    extensions.checks."${prefix}-vector" =
      pkgs.runCommand "${prefix}-vector-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${keyboardShared}:${shared}
        python3 -B -m unittest discover -s ${shared} -p test_vectorprefs.py
        ${lib.concatMapStringsSep "\n" (manifest: ''
          python3 -B ${shared}/vectorprefs.py --manifest ${manifest} --check-manifest
        '') (lib.attrValues manifests)}
        touch "$out"
      '';
  };
}
