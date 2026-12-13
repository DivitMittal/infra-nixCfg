# Syncthing-Fork (com.github.catfriend1.syncthingfork) without the onboarding
# wizard: keys, device name, peers, folders and app preferences are applied
# over adb + root by ./lib/syncthing.py. Runtime permissions the wizard would
# ask for are declared here too and handed to nix-android's own options.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.syncthing;
  inherit (config.extensions) prefix;
  shared = ./lib;
  keyboardShared = ./keyboard;

  manifest = pkgs.writeText "${prefix}-syncthing.json" (builtins.toJSON {
    inherit (cfg) package name settings;
    devices = lib.mapAttrs (_: d: {inherit (d) id addresses;}) cfg.devices;
    folders =
      lib.mapAttrs (id: f: {
        inherit (f) path type devices;
        label =
          if f.label == null
          then id
          else f.label;
      })
      cfg.folders;
  });
in {
  options.extensions.syncthing = {
    enable = mkEnableOption "declarative Syncthing-Fork setup";
    package = mkOption {
      type = types.str;
      default = "com.github.catfriend1.syncthingfork";
      description = "Android package name.";
    };
    name = mkOption {
      type = types.str;
      default = config.device.name;
      defaultText = lib.literalExpression "config.device.name";
      description = "This phone's Syncthing device name.";
    };
    devices = mkOption {
      type = types.attrsOf (types.submodule {
        options = {
          id = mkOption {
            type = types.str;
            description = "Syncthing device ID.";
          };
          addresses = mkOption {
            type = types.listOf types.str;
            default = ["dynamic"];
            description = "Device addresses.";
          };
        };
      });
      default = {};
      description = "Remote devices, keyed by name. Devices added on the phone are kept.";
    };
    folders = mkOption {
      type = types.attrsOf (types.submodule {
        options = {
          label = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = "Folder label; defaults to the folder ID.";
          };
          path = mkOption {
            type = types.str;
            description = "Absolute path under /storage/emulated/0.";
          };
          type = mkOption {
            type = types.enum ["sendreceive" "sendonly" "receiveonly" "receiveencrypted"];
            default = "sendreceive";
            description = "Folder type.";
          };
          devices = mkOption {
            type = types.listOf types.str;
            default = [];
            description = "Names from `devices` to share this folder with.";
          };
        };
      });
      default = {};
      description = "Folders, keyed by Syncthing folder ID (must match the peers' IDs).";
    };
    settings = mkOption {
      type = types.attrsOf (types.oneOf [types.bool types.str types.int types.float]);
      default = {};
      example = {
        always_run_in_background = true;
        run_on_mobile_data = false;
      };
      description = "App SharedPreferences (keys from the app's Constants.java).";
    };
    identity = mkOption {
      type = types.attrsOf types.str;
      default = config.extensions.identity;
      defaultText = lib.literalExpression "config.extensions.identity";
      description = "getprop values the connected device must report.";
    };
  };

  config = mkIf cfg.enable {
    # What the onboarding wizard would request. Declared through nix-android
    # so `android-rebuild switch` converges them before the reconciler runs.
    android.permissions.${cfg.package}.grant = [
      "android.permission.POST_NOTIFICATIONS"
      "android.permission.ACCESS_LOCAL_NETWORK"
    ];
    android.appOps.${cfg.package} = {
      MANAGE_EXTERNAL_STORAGE = "allow";
      RUN_ANY_IN_BACKGROUND = "allow";
    };
    android.batteryOptimization.exempt = [cfg.package];

    extensions.packages."${prefix}-syncthing" = pkgs.writeShellApplication {
      name = "${prefix}-syncthing";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboardShared}:${shared}
        exec python3 -B ${shared}/syncthing.py --manifest ${manifest} \
          ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--identity ${lib.escapeShellArg "${k}=${v}"}") cfg.identity)} "$@"
      '';
    };

    extensions.checks."${prefix}-syncthing" =
      pkgs.runCommand "${prefix}-syncthing-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${keyboardShared}:${shared}
        python3 -B -m unittest discover -s ${shared} -p test_syncthing.py
        python3 -B ${shared}/syncthing.py --manifest ${manifest} --check-manifest
        touch "$out"
      '';
  };
}
