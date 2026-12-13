# KOReader shared-storage configuration (patches, settings, plugins), built as
# a pinned bundle and pushed by ./koreader/deploy.py. nix-android only owns the
# KOReader APK; this owns /sdcard/koreader.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.koreader;
  inherit (config.extensions) prefix;
  pins = builtins.fromJSON (builtins.readFile (cfg.source + /sources.json));
  # Files in the payload's patches/, settings/ and news/, then the plugins, then the manifest.
  payloadFiles = dir: let
    path = cfg.source + "/payload/${dir}";
  in
    lib.optionals (builtins.pathExists path)
    (map (name: "${dir}/${name}") (lib.attrNames (lib.filterAttrs (_: type: type == "regular") (builtins.readDir path))));
  defaultManaged =
    lib.concatMap payloadFiles ["patches" "settings" "news"]
    ++ map (name: "plugins/${name}.koplugin") cfg.plugins
    ++ [".${prefix}-manifest.sha256"];
  deployArgs = lib.cli.toGNUCommandLineShell {} {
    inherit prefix;
    name = config.device.name;
    managed = cfg.managed;
    backup = cfg.extraBackups;
  };
  installPlugin = name: let
    archive = pkgs.fetchurl {inherit (pins.${name}) url sha256;};
  in ''
    unzip -q ${archive} -d "$out/plugins"
    test -f "$out/plugins/${name}.koplugin/main.lua"
  '';
  bundle =
    pkgs.runCommand "${prefix}-koreader-${pins.koreaderVersion}" {
      nativeBuildInputs = [pkgs.unzip pkgs.coreutils];
    } ''
      mkdir -p "$out/plugins"
      ${lib.concatMapStringsSep "\n" installPlugin cfg.plugins}
      cp -R ${cfg.source + /payload}/. "$out/"
      chmod -R u+w "$out"
      cd "$out"
      find patches settings news plugins -type f -print0 \
        | sort -z | xargs -0 sha256sum > .${prefix}-manifest.sha256
    '';
in {
  options.extensions.koreader = {
    enable = mkEnableOption "the KOReader configuration bundle";
    source = mkOption {
      type = types.path;
      description = "Directory with sources.json (plugin pins), payload/ and test_config.lua.";
    };
    plugins = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Plugins from sources.json to unpack into the bundle.";
    };
    managed = mkOption {
      type = types.listOf types.str;
      default = defaultManaged;
      defaultText = lib.literalExpression ''the payload's patches/, settings/ and news/ files, then each plugin, then ".''${prefix}-manifest.sha256"'';
      description = "Bundle paths that replace the reader's copies, in order. Must include the bundle manifest.";
    };
    extraBackups = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["settings/fastreader.lua"];
      description = "Reader files besides settings.reader.lua and settings/profiles.lua to back up before deploying, such as settings a plugin rewrites at startup.";
    };
  };

  config = mkIf cfg.enable {
    extensions.packages = {
      "${prefix}-koreader" = bundle;
      "${prefix}-koreader-deploy" = pkgs.writeShellApplication {
        name = "${prefix}-koreader-deploy";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          exec python3 -B ${./koreader/deploy.py} ${deployArgs} --bundle ${bundle} "$@"
        '';
      };
    };

    extensions.checks."${prefix}-koreader" =
      pkgs.runCommand "${prefix}-koreader-tests" {
        nativeBuildInputs = [pkgs.luajit pkgs.python3 pkgs.coreutils];
      } ''
        luajit ${cfg.source + /test_config.lua} ${cfg.source + /payload}
        python3 -B -m unittest discover -s ${./koreader} -p test_deploy.py
        (cd ${bundle} && sha256sum -c --quiet .${prefix}-manifest.sha256)
        touch "$out"
      '';
  };
}
