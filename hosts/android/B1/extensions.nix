# B1 extensions beyond nix-android's adb-shell surface: shared feature modules
# from nix-android-extensions plus the Boox controller, Magisk media and TWRP image.
{
  config,
  pkgs,
  ...
}: let
  source = ./.;
  identity = builtins.fromJSON (builtins.readFile ./identity.json);
  profile = pkgs.writeText "b1-device-profile.json" (builtins.toJSON (identity
    // {
      inherit (config.android) settings;
      # Default-app roles, like M1's android.defaultApps. Android 11 lacks
      # `cmd role get-role-holders`, so b1-device reads `dumpsys role` and sets
      # them after the nix-android switch. The Onyx launcher stays enabled for
      # its sleep-screen dependencies; inkOS only takes the Home role.
      roles = {
        "android.app.role.HOME" = "app.inkos";
        "android.app.role.BROWSER" = "info.plateaukao.einkbro";
      };
    }));
  media =
    pkgs.runCommand "b1-media" {
      nativeBuildInputs = [(pkgs.python3.withPackages (ps: [ps.pillow]))];
      dejavu = pkgs.dejavu_fonts;
    } ''
      python3 ${./magisk/media/build.py} "$out" "$dejavu/share/fonts/truetype/DejaVuSans.ttf"
    '';
  magiskManifest = pkgs.writeText "b1-magisk-manifest.json" (builtins.toJSON (import ./magisk/magisk.nix {inherit media pkgs;}));
in {
  extensions = {
    keyboard = {
      enable = true;
      driver = "${source}/keyboard";
      pythonPath = ["${source}/controller"];
      args = ["--profile" "${profile}"];
    };

    koreader = {
      enable = true;
      source = ./koreader;
      plugins = ["koassistant" "zenos"];
    };

    # Syncthing-Fork without the onboarding wizard, mirroring M1
    # (`nix run .#b1-syncthing -- --serial SERIAL apply --pair-local L1`).
    # Same "default" folder ID as L1's ~/Sync, so books dropped there reach B1.
    syncthing = {
      enable = true;
      identity = {
        "ro.product.model" = "C69_M_STAR";
        "ro.product.device" = "C69_M_STAR";
      };
      devices.L1.id = "PR66FUD-TEJB5XS-D7VZRPU-U6FVSZP-6NMHTSC-HZGA7E6-DQRD7LY-7SKJPQ4";
      folders.default = {
        label = "Sync";
        path = "/storage/emulated/0/Sync";
        devices = ["L1"];
      };
      settings = {
        always_run_in_background = true;
        broadcast_service_control = true;
        run_on_wifi = true;
        run_on_metered_wifi = false;
        run_on_mobile_data = false;
        respect_battery_saving = true;
      };
    };

    packages = {
      b1-device = pkgs.writeShellApplication {
        name = "b1-device";
        runtimeInputs = [pkgs.android-tools pkgs.nix pkgs.python3];
        text = ''
          exec python3 ${source}/controller/controller.py --profile ${profile} "$@"
        '';
      };

      b1-media = media;

      b1-magisk = pkgs.writeShellApplication {
        name = "b1-magisk";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          export PYTHONPATH=${source}/controller
          exec python3 -B ${source}/magisk/magisk.py --profile ${profile} --manifest ${magiskManifest} "$@"
        '';
      };

      # Acquiring an image never boots, flashes or modifies the reader.
      b1-recovery = pkgs.fetchurl {
        name = "b1-twrp-${identity.recovery.version}.img";
        inherit (identity.recovery) url sha256;
      };
    };

    checks.b1-device =
      pkgs.runCommand "b1-device-tests" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        python3 -B -m unittest discover -s ${source}/controller -p test_controller.py
        touch "$out"
      '';
  };
}
