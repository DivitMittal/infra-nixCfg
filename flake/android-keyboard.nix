{
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    keyboard = ../hosts/android/keyboard;
    aeraTheme = pkgs.writeText "m1-aera-theme.json" (builtins.toJSON (import ../hosts/android/M1/recovery/theme.nix));
    # Every module is fetched into the store by hash; `enable` defaults to true.
    # `absent = true` stages an uninstall instead of fetching an archive.
    ksuManifest = pkgs.writeText "m1-ksu-modules.json" (builtins.toJSON (lib.mapAttrs (id: m:
        if m.absent or false
        then {absent = true;}
        else {
          enable = m.enable or true;
          order = m.order or 100;
          archive = pkgs.fetchurl {
            inherit (m) url sha256;
            name = "${id}.zip";
          };
        }) (import ../hosts/android/M1/kernelsu/modules.nix)
      // {
        m1_warp = {
          enable = true;
          archive = import ../hosts/android/M1/kernelsu/warp {inherit pkgs;};
        };
      }));
    ksuRoot = pkgs.writeText "m1-ksu-root.json" (builtins.toJSON (import ../hosts/android/M1/kernelsu/root.nix));
    ksuTailscale = pkgs.writeText "m1-tailscale.json" (builtins.toJSON (import ../hosts/android/M1/kernelsu/tailscale.nix));
    ksuDetach = pkgs.writeText "m1-zygisk-detach.json" (builtins.toJSON (import ../hosts/android/M1/kernelsu/zygisk-detach.nix));
    ksuDuck = pkgs.writeText "m1-duckusb.json" (builtins.toJSON (import ../hosts/android/M1/kernelsu/duckusb.nix));
    ksuHma = pkgs.writeText "m1-hma-oss.json" (builtins.toJSON (import ../hosts/android/M1/kernelsu/hma.nix));
    ksuNuke = pkgs.writeText "m1-app-nuker.json" (builtins.toJSON (import ../hosts/android/M1/kernelsu/nuke.nix));
    ksuVector = pkgs.writeText "m1-vector-scopes.json" (builtins.toJSON (import ../hosts/android/M1/vector/scopes.nix));
    ksuUninstall = pkgs.writeText "m1-uninstall.json" (builtins.toJSON (import ../hosts/android/M1/kernelsu/uninstall.nix));
    ksuHiding = pkgs.writeText "m1-ksu-hiding.json" (builtins.toJSON (import ../hosts/android/M1/kernelsu/hiding.nix));
  in {
    packages.m1-warp-provision = pkgs.writeShellApplication {
      name = "m1-warp-provision";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        exec python3 -B ${../hosts/android/M1/kernelsu/warp/provision.py} --port ${toString (import ../hosts/android/M1/kernelsu/warp/pilot.nix).port} "$@"
      '';
    };

    packages.m1-aera-plugins = pkgs.linkFarm "m1-aera-plugins" (lib.mapAttrsToList
      (_: plugin: let
        name = builtins.baseNameOf plugin.url;
      in {
        inherit name;
        path = pkgs.fetchurl {inherit (plugin) url sha256;};
      }) (import ../hosts/android/M1/recovery/plugins.nix));

    packages.m1-aera-theme = pkgs.writeShellApplication {
      name = "m1-aera-theme";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        exec python3 -B ${../hosts/android/M1/recovery/aera_theme.py} --manifest ${aeraTheme} "$@"
      '';
    };

    checks.m1-aera-theme =
      pkgs.runCommand "m1-aera-theme-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        python3 -B -m unittest discover -s ${../hosts/android/M1/recovery} -p test_aera_theme.py
        touch "$out"
      '';

    checks.m1-termux-source-lock = let
      sources = import ../hosts/android/release-sources.nix;
      pin = sources.termux-launcher-nix.src;
      lock = (builtins.fromJSON (builtins.readFile ../hosts/android/M1/apps.lock.json)).packages."com.termux.launcher.nix";
    in
      pkgs.runCommand "m1-termux-source-lock" {nativeBuildInputs = [pkgs.python3];} ''
        python3 - ${lib.escapeShellArgs [pin.url pin.sha256 lock.url lock.sha256]} <<'PY'
        import base64
        import sys

        pin_url, pin_hash, lock_url, lock_hash = sys.argv[1:]
        if pin_url != lock_url or base64.b64decode(pin_hash.removeprefix("sha256-")).hex() != lock_hash:
            sys.exit("Termux Launcher nvfetcher pin and M1 APK lock differ; refresh and review the APK lock.")
        PY
        touch "$out"
      '';

    checks.m1-termux-x11-repair = pkgs.runCommand "m1-termux-x11-repair" {} ''
      bash ${../tests/shell/termux-x11-repair.sh} ${../common/hosts/droid-launcher/repair-x11.sh}
      touch "$out"
    '';

    packages.m1-keyboard = pkgs.writeShellApplication {
      name = "m1-keyboard";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboard}
        exec python3 -B ${../hosts/android/M1/keyboard}/keyboard.py --layout ${keyboard}/layout.xml "$@"
      '';
    };

    checks.android-keyboard =
      pkgs.runCommand "android-keyboard-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        export PYTHONPATH=${keyboard}
        python3 -B -m unittest discover -s ${keyboard} -p test_deploy.py
        python3 -B -m unittest discover -s ${../hosts/android/M1/keyboard} -p test_keyboard.py
        python3 -B -m unittest discover -s ${../hosts/android/M1/kernelsu} -p test_ksu.py
        python3 -B -m unittest discover -s ${../hosts/android/M1/kernelsu/warp} -p test_provision.py
        touch "$out"
      '';

    packages.m1-ksu = pkgs.writeShellApplication {
      name = "m1-ksu";
      runtimeInputs = [pkgs.android-tools pkgs.python3];
      text = ''
        export PYTHONPATH=${keyboard}
        exec python3 -B ${../hosts/android/M1/kernelsu}/ksu.py --manifest ${ksuManifest} --tailscale ${ksuTailscale} --root ${ksuRoot} --detach ${ksuDetach} --hiding ${ksuHiding} --duck ${ksuDuck} --hma ${ksuHma} --nuke ${ksuNuke} --vector ${ksuVector} --uninstall ${ksuUninstall} "$@"
      '';
    };
  };
}
