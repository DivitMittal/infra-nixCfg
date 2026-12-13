# KernelSU/ReSukiSU modules and root-side settings for a rooted device,
# reconciled over adb by ./kernelsu/ksu.py as `<prefix>-ksu`
# (`nix run .#<prefix>-ksu -- --serial SERIAL plan|apply`).
#
# Every module archive is fetched into the store by hash. Each other setting
# is optional: leaving it null skips that reconciler, while an empty list or
# attrset clears what the device holds.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types literalExpression;
  cfg = config.extensions.kernelsu;
  inherit (config.extensions) prefix;
  json = name: value: pkgs.writeText name (builtins.toJSON value);
  nullOrJson = name: value:
    if value == null
    then null
    else json name value;

  module = types.submodule {
    options = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether the module stays enabled after install.";
      };
      order = mkOption {
        type = types.int;
        default = 100;
        description = "Install order; lower goes first (e.g. a Zygisk framework before modules whose installer needs it). Ties keep name order.";
      };
      absent = mkOption {
        type = types.bool;
        default = false;
        description = "Uninstall this module instead of installing it.";
      };
      archive = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = "Module zip to install. Takes precedence over `url`.";
      };
      url = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Release URL of the module zip, fetched with `sha256`.";
      };
      sha256 = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Hash of the module zip at `url`.";
      };
    };
  };

  manifest = json "${prefix}-ksu-modules.json" (lib.mapAttrs (id: m:
    if m.absent
    then {absent = true;}
    else {
      inherit (m) enable order;
      archive =
        if m.archive != null
        then m.archive
        else if m.url != null && m.sha256 != null
        then
          pkgs.fetchurl {
            inherit (m) url sha256;
            name = "${id}.zip";
          }
        else throw "extensions.kernelsu.modules.${id}: set `archive`, or `url` and `sha256`";
    })
  cfg.modules);

  args = lib.filterAttrs (_: v: v != null) {
    inherit manifest;
    identity = lib.mapAttrsToList (key: value: "${key}=${value}") cfg.identity;
    tailscale = nullOrJson "${prefix}-tailscale.json" cfg.shellscaled;
    root = nullOrJson "${prefix}-ksu-root.json" cfg.rootGrants;
    detach = nullOrJson "${prefix}-zygisk-detach.json" cfg.detach;
    hiding = nullOrJson "${prefix}-ksu-hiding.json" cfg.hiding;
    duck = nullOrJson "${prefix}-duckusb.json" cfg.duckusb;
    hma = nullOrJson "${prefix}-hma-oss.json" cfg.hma;
    nuke = nullOrJson "${prefix}-app-nuker.json" cfg.appNuker;
    vector = nullOrJson "${prefix}-vector-scopes.json" cfg.vectorScopes;
    uninstall = nullOrJson "${prefix}-uninstall.json" cfg.uninstall;
  };

  nullOr = type: description:
    mkOption {
      type = types.nullOr type;
      default = null;
      inherit description;
    };
  packages = types.listOf types.str;
  settings = types.attrsOf types.anything;
in {
  options.extensions.kernelsu = {
    enable = mkEnableOption "the KernelSU module and root-settings reconciler";

    identity = mkOption {
      type = types.attrsOf types.str;
      default = config.extensions.identity;
      defaultText = literalExpression "config.extensions.identity";
      description = "getprop values the device must report before anything is read as root or changed. At least one is required.";
    };

    modules = mkOption {
      type = types.attrsOf module;
      default = {};
      description = "KernelSU modules by ID; each name must equal the zip's module.prop `id=`.";
    };

    shellscaled = nullOr settings "Shellscaled client preferences (`hostname`, `magicDNS`, `acceptRoutes`), applied when the `shellscaled` module is declared and enabled.";
    rootGrants = nullOr packages "Packages allowed root in the KernelSU manager; every other app is revoked. `com.android.shell` is never touched.";
    detach = nullOr packages "Packages zygisk-detach hides from Play Store updates, written exactly. The same list becomes Aurora Store's update blacklist.";
    hiding = nullOr settings "ksud features, susfs4ksu config keys and paths that must be absent.";
    duckusb = nullOr settings "DuckUSB (Zygisk) config keys and targets; unlisted keys keep their device value.";
    hma = nullOr settings "HMA-OSS config, in the app's own export format minus `configVersion`.";
    appNuker = nullOr packages "System packages System App Nuker removes, written exactly; reboot to apply.";
    vectorScopes = nullOr (types.attrsOf packages) "Vector (LSPosed) module -> app scope list.";
    uninstall = nullOr packages "Preinstalled user apps to `pm uninstall --user 0`.";

    pythonPath = mkOption {
      type = types.listOf types.path;
      default = [./keyboard];
      description = "PYTHONPATH for ksu.py; must provide the shared `deploy` module.";
    };
  };

  config = mkIf cfg.enable {
    extensions.packages."${prefix}-ksu" =
      (pkgs.writeShellApplication {
        name = "${prefix}-ksu";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          export PYTHONPATH=${lib.concatMapStringsSep ":" (path: "${path}") cfg.pythonPath}
          exec python3 -B ${./kernelsu}/ksu.py ${lib.cli.toGNUCommandLineShell {} args} "$@"
        '';
      }).overrideAttrs (old: {
        # The generated declarations, for `nix eval .#<prefix>-ksu.declarations.detach.text`.
        passthru = (old.passthru or {}) // {declarations = args;};
      });

    extensions.checks."${prefix}-ksu" =
      pkgs.runCommand "${prefix}-ksu-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${lib.concatMapStringsSep ":" (path: "${path}") cfg.pythonPath}
        python3 -B -m unittest discover -s ${./kernelsu} -p test_ksu.py
        touch "$out"
      '';
  };
}
