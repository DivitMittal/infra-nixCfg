# RexPocket (Rex terminal multiplexer client) hosts and preferences, written
# straight into the app's SharedPreferences over adb + root by
# ./lib/rexpocket.py. nix-android only owns the APK; this owns the
# `rexpocket` prefs file, so hosts never have to be typed in on the phone.
#
# SSH hosts (`sshUser` set) declare only the account and endpoint. Their
# password/private key is sealed by the phone's Android keystore and the host key
# fingerprint is confirmed in the app, so the reconciler carries those fields
# over from the existing entry with the same ID, host, port and user, and never
# writes them itself. Hosts added by hand in the app (other IDs) are kept.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.rexpocket;
  inherit (config.extensions) prefix;
  shared = ./lib;
  keyboardShared = ./keyboard; # AdbDevice/root_shell helpers

  # Stable UUID per host name so re-applying keeps per-host app state
  # (last session, cached session list, pane memory).
  uuid = name: let
    h = builtins.hashString "sha256" "rexpocket/${name}";
    s = i: n: builtins.substring i n h;
  in "${s 0 8}-${s 8 4}-4${s 13 3}-a${s 17 3}-${s 20 12}";

  hostType = types.submodule ({name, ...}: {
    options = {
      label = mkOption {
        type = types.str;
        default = name;
        description = "Name shown in the host list.";
      };
      host = mkOption {
        type = types.str;
        description = "Address or MagicDNS name of the Rex server.";
      };
      port = mkOption {
        type = types.nullOr types.port;
        default = null;
        description = "Rex listener port, or the SSH port for SSH hosts. Default 7297, or 22 with `sshUser`.";
      };
      sshUser = mkOption {
        type = types.str;
        default = "";
        description = "SSH account; non-empty reaches Rex through an SSH tunnel instead of a listener.";
      };
      plaintext = mkOption {
        type = types.bool;
        default = true;
        description = "Plain HTTP/WebSocket (a Rex `--extra-listen` port) instead of TLS.";
      };
      viaTailscale = mkOption {
        type = types.bool;
        default = false;
        description = "Dial through the app's built-in Tailscale node.";
      };
    };
  });

  manifest = pkgs.writeText "${prefix}-rexpocket.json" (builtins.toJSON {
    hosts =
      lib.mapAttrsToList (name: h: {
        id = uuid name;
        inherit (h) label host plaintext viaTailscale sshUser;
        port =
          if h.port != null
          then h.port
          else if h.sshUser != ""
          then 22
          else 7297;
        sshPassword = "";
        sshPrivateKey = "";
        sshPassphrase = "";
        sshHostKey = "";
      })
      cfg.hosts;
    inherit (cfg) settings;
  });
in {
  options.extensions.rexpocket = {
    enable = mkEnableOption "declarative RexPocket hosts and preferences";
    package = mkOption {
      type = types.str;
      default = "me.leaver.rexpocket";
      description = "Android package name of RexPocket.";
    };
    hosts = mkOption {
      type = types.attrsOf hostType;
      default = {};
      description = "Rex servers. Declared IDs are replaced; hosts added in the app are kept.";
    };
    settings = mkOption {
      type = types.attrsOf (types.oneOf [types.bool types.str types.float types.int]);
      default = {};
      example = {
        design_mode = "Dark";
        background_alerts = true;
        font_scale = 1.0;
      };
      description = ''
        Raw SharedPreferences keys (see RexPocket's HostStore.kt). Booleans,
        strings and floats map to the matching XML element; ints to <int>.
        Unlisted keys are left alone.
      '';
    };
    identity = mkOption {
      type = types.attrsOf types.str;
      default = config.extensions.identity;
      defaultText = lib.literalExpression "config.extensions.identity";
      example = {"ro.product.model" = "CPH2767";};
      description = "getprop values the connected device must report before anything is changed.";
    };
  };

  config = mkIf cfg.enable {
    extensions.packages."${prefix}-rexpocket" = pkgs.writeShellApplication {
      name = "${prefix}-rexpocket";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboardShared}:${shared}
        exec python3 -B ${shared}/rexpocket.py --manifest ${manifest} --package ${lib.escapeShellArg cfg.package} \
          ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--identity ${lib.escapeShellArg "${k}=${v}"}") cfg.identity)} "$@"
      '';
    };

    extensions.checks."${prefix}-rexpocket" =
      pkgs.runCommand "${prefix}-rexpocket-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${keyboardShared}:${shared}
        python3 -B -m unittest discover -s ${shared} -p test_rexpocket.py
        python3 -B -m unittest discover -s ${shared} -p test_prefs.py
        python3 -B ${shared}/rexpocket.py --manifest ${manifest} --check-manifest
        touch "$out"
      '';
  };
}
