{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.extensions.titanium;
  inherit (config.extensions) prefix;
  shared = ./lib;
  manifest = pkgs.writeText "${prefix}-titanium.json" (builtins.toJSON cfg.extensions);
  run = "python3 -B ${shared}/titanium.py --manifest ${manifest}";
in {
  options.extensions.titanium = {
    extensions = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Chrome Web Store IDs to declare through Titanium's external extension loader. Unlisted declarations are left alone.";
    };
    identity = mkOption {
      type = types.attrsOf types.str;
      default = config.extensions.identity;
      defaultText = lib.literalExpression "config.extensions.identity";
      description = "Required Android getprop values.";
    };
  };
  config = lib.mkIf (cfg.extensions != []) {
    extensions.packages."${prefix}-titanium" = pkgs.writeShellApplication {
      name = "${prefix}-titanium";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${./keyboard}:${shared}
        exec ${run} ${lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "--identity ${lib.escapeShellArg "${k}=${v}"}") cfg.identity)} "$@"
      '';
    };
    extensions.checks."${prefix}-titanium" = pkgs.runCommand "${prefix}-titanium-tests" {nativeBuildInputs = [pkgs.python3];} ''
      export PYTHONPATH=${./keyboard}:${shared}
      python3 -B -m unittest discover -s ${shared} -p test_titanium.py
      ${run} --check-manifest
      touch "$out"
    '';
  };
}
