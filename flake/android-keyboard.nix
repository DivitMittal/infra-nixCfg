{
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    keyboard = ../hosts/android/keyboard;
    aeraTheme = pkgs.writeText "m1-aera-theme.json" (builtins.toJSON (import ../hosts/android/M1/aera-theme.nix));
    # Every module is fetched into the store by hash; `enable` defaults to true.
    ksuManifest = pkgs.writeText "m1-ksu-modules.json" (builtins.toJSON (lib.mapAttrs (id: m: {
      enable = m.enable or true;
      order = m.order or 100;
      archive = pkgs.fetchurl {
        inherit (m) url sha256;
        name = "${id}.zip";
      };
    }) (import ../hosts/android/M1/ksu-modules.nix)));
  in {
    packages.m1-aera-plugins = pkgs.linkFarm "m1-aera-plugins" (lib.mapAttrsToList
      (_: plugin: let
        name = builtins.baseNameOf plugin.url;
      in {
        inherit name;
        path = pkgs.fetchurl {inherit (plugin) url sha256;};
      }) (import ../hosts/android/M1/aera-plugins.nix));

    packages.m1-aera-theme = pkgs.writeShellApplication {
      name = "m1-aera-theme";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        exec python3 -B ${../hosts/android/M1/aera_theme.py} --manifest ${aeraTheme} "$@"
      '';
    };

    checks.m1-aera-theme =
      pkgs.runCommand "m1-aera-theme-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        python3 -B -m unittest discover -s ${../hosts/android/M1} -p test_aera_theme.py
        touch "$out"
      '';

    packages.m1-keyboard = pkgs.writeShellApplication {
      name = "m1-keyboard";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboard}
        exec python3 -B ${../hosts/android/M1}/keyboard.py --layout ${keyboard}/layout.xml "$@"
      '';
    };

    checks.android-keyboard =
      pkgs.runCommand "android-keyboard-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${keyboard}
        python3 -B -m unittest discover -s ${keyboard} -p test_deploy.py
        python3 -B -m unittest discover -s ${../hosts/android/M1} -p test_keyboard.py
        python3 -B -m unittest discover -s ${../hosts/android/M1} -p test_ksu.py
        touch "$out"
      '';

    packages.m1-ksu = pkgs.writeShellApplication {
      name = "m1-ksu";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboard}
        exec python3 -B ${../hosts/android/M1}/ksu.py --manifest ${ksuManifest} "$@"
      '';
    };
  };
}
