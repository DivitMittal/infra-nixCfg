{
  config,
  pkgs,
  lib,
  hostPlatform,
  ...
}: let
  cfg = config.devices.fiio.btr13;
  # Pinned so a rebuild cannot change the packet builder underneath a profile.
  # Bump deliberately. The BTR13 entry in this release is transcribed from
  # FiiO's app, not verified on this hardware, so the first real session is
  # `fiioctl info` and `fiioctl peq show` before any batch is applied.
  fiioctl = lib.custom.mkUvxBin "fiioctl" "--from fiioctl==0.3.0 fiioctl";

  gain = lib.types.numbers.between (-12) 12;
  bandType = lib.types.submodule {
    options = {
      freq = lib.mkOption {
        type = lib.types.ints.between 20 20000;
        description = "Center or corner frequency in Hz.";
      };
      gain = lib.mkOption {
        type = gain;
        default = 0;
        description = "Band gain in dB. The hardware stores whole tenths.";
      };
      q = lib.mkOption {
        type = lib.types.numbers.between 0.1 20;
        default = 0.7;
        description = "Filter Q.";
      };
      filter = lib.mkOption {
        type = lib.types.enum ["peak" "low-shelf" "high-shelf" "low-pass" "high-pass"];
        default = "peak";
        description = "Biquad type. FiiO's own app writes peak for every user band.";
      };
    };
  };

  batch = let
    switch = {
      op = "set";
      name = "eq-switch";
      value = cfg.eq.enable;
    };
    preamp = {
      op = "set";
      name = "eq-gain";
      value = cfg.eq.preamp;
    };
    bands =
      lib.imap0 (index: b: {
        op = "band";
        inherit index;
        inherit (b) freq gain q filter;
      })
      cfg.eq.bands;
    save = lib.optional (cfg.eq.save != null) {
      op = "save";
      slot = cfg.eq.save;
    };
  in
    pkgs.writeText "btr13.batch.jsonl"
    (lib.concatMapStringsSep "\n" builtins.toJSON ([switch preamp] ++ bands ++ save) + "\n");

  apply = pkgs.writeShellScriptBin "btr13-apply" ''
    set -euo pipefail
    batch=${lib.escapeShellArg batch}
    dry=1
    for arg in "$@"; do
      case "$arg" in
        --write) dry=0 ;;
        *) echo "usage: btr13-apply [--write]" >&2; exit 2 ;;
      esac
    done

    info=$(${fiioctl}/bin/fiioctl info --json)
    product=$(${pkgs.jq}/bin/jq -er '.product' <<<"$info")
    verified=$(${pkgs.jq}/bin/jq -er '.verified_on_hardware' <<<"$info")
    if [ "$product" != "FIIO BTR13" ]; then
      echo "refusing: attached device is '$product', expected FIIO BTR13" >&2
      exit 3
    fi
    if [ "$verified" != "true" ]; then
      echo "note: fiioctl's BTR13 profile is not verified on hardware; compare a read band with the device display before --write" >&2
    fi

    if [ "$dry" -eq 1 ]; then
      exec ${fiioctl}/bin/fiioctl --dry-run batch < "$batch"
    fi
    exec ${fiioctl}/bin/fiioctl batch < "$batch"
  '';
in {
  options.devices.fiio.btr13 = {
    enable = lib.mkEnableOption "FiiO BTR13 profile, applied manually over USB-C in PC mode";

    eq = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "EQ master switch.";
      };
      preamp = lib.mkOption {
        type = gain;
        default = 0;
        description = "Global EQ gain in dB. fiioctl quantizes this to whole decibels.";
      };
      save = lib.mkOption {
        type = lib.types.nullOr (lib.types.enum ["user1" "user2" "user3"]);
        default = "user1";
        description = "User slot to persist into. Null leaves the curve unsaved.";
      };
      bands = lib.mkOption {
        type = lib.types.listOf bandType;
        default = [];
        description = "Parametric bands, index 0 first. The BTR13 has 10.";
      };
    };
  };

  config = lib.mkIf (cfg.enable && hostPlatform.isDarwin) {
    assertions = [
      {
        assertion = builtins.elem config.hostSpec.hostName ["L1" "ASL1"];
        message = "devices.fiio.btr13 is only applied from the Macs the DAC plugs into (L1, ASL1)";
      }
      {
        assertion = lib.length cfg.eq.bands <= 10;
        message = "devices.fiio.btr13.eq.bands: the BTR13 has 10 bands, got ${toString (lib.length cfg.eq.bands)}";
      }
    ];

    home.packages = [fiioctl apply];
    xdg.configFile."fiio/btr13.jsonl".source = batch;
  };
}
