# Unexpected Keyboard as the system IME, reconciled over adb by the shared
# ./keyboard/deploy.py. Each device supplies a small driver (keyboard.py +
# test_keyboard.py) for its own identity and stock-IME handling.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.keyboard;
  inherit (config.extensions) prefix;
  shared = ./keyboard;
  pythonPath = lib.concatMapStringsSep ":" (path: "${path}") ([shared] ++ cfg.pythonPath);
in {
  options.extensions.keyboard = {
    enable = mkEnableOption "the Unexpected Keyboard reconciler";
    layout = mkOption {
      type = types.path;
      default = shared + /layout.xml;
      description = "Unexpected Keyboard layout XML to install.";
    };
    driver = mkOption {
      type = types.path;
      description = "Directory with the device's keyboard.py and test_keyboard.py.";
    };
    pythonPath = mkOption {
      type = types.listOf types.path;
      default = [];
      description = "Extra PYTHONPATH entries the driver imports from.";
    };
    args = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Extra arguments passed to the driver before user arguments.";
    };
  };

  config = mkIf cfg.enable {
    extensions.packages."${prefix}-keyboard" = pkgs.writeShellApplication {
      name = "${prefix}-keyboard";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${lib.escapeShellArg pythonPath}
        exec python3 -B ${cfg.driver}/keyboard.py ${lib.escapeShellArgs cfg.args} --layout ${cfg.layout} "$@"
      '';
    };

    extensions.checks."${prefix}-keyboard" =
      pkgs.runCommand "${prefix}-keyboard-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${lib.escapeShellArg pythonPath}
        python3 -B -m unittest discover -s ${shared} -p test_deploy.py
        python3 -B -m unittest discover -s ${cfg.driver} -p test_keyboard.py
        touch "$out"
      '';
  };
}
