{
  config,
  pkgs,
  lib,
  hostPlatform,
  ...
}: let
  cfg = config.devices.audiocular.aura;
  dacPeq = pkgs.custom.dac-peq;

  # dac-peq's preset schema. PK/LSQ/HSQ are the only filter types its
  # WalkPlay codec encodes.
  filterCode = {
    peak = "PK";
    low-shelf = "LSQ";
    high-shelf = "HSQ";
  };
  bandType = lib.types.submodule {
    options = {
      freq = lib.mkOption {
        type = lib.types.ints.between 20 20000;
        description = "Center or corner frequency in Hz.";
      };
      gain = lib.mkOption {
        type = lib.types.numbers.between (-12) 12;
        default = 0;
        description = "Band gain in dB.";
      };
      q = lib.mkOption {
        type = lib.types.numbers.between 0.1 10;
        default = 0.7;
        description = "Filter Q.";
      };
      filter = lib.mkOption {
        type = lib.types.enum (lib.attrsets.attrNames filterCode);
        default = "peak";
        description = "Biquad type.";
      };
    };
  };

  preset = pkgs.writeText "aura.json" (builtins.toJSON {
    name = "aura";
    description = "Declarative Audiocular Aura profile";
    preamp = cfg.eq.preamp;
    bands =
      lib.imap1 (index: b: {
        inherit index;
        type = filterCode.${b.filter};
        inherit (b) freq;
        inherit (b) gain;
        inherit (b) q;
      })
      cfg.eq.bands;
  });

  apply = pkgs.writeShellScriptBin "aura-apply" ''
    set -euo pipefail
    preset=${lib.escapeShellArg preset}
    mode=dry
    for arg in "$@"; do
      case "$arg" in
        --ram) mode=ram ;;
        --flash) mode=flash ;;
        *) echo "usage: aura-apply [--ram|--flash]" >&2; exit 2 ;;
      esac
    done

    # 0x43C9 is the Audiocular Aura in the WalkPlay scheme-16 catalog.
    # The product string check refuses a different 0x3302 dongle on the same bus.
    info=$(${lib.getExe dacPeq} scan)
    if ! grep -q "Audiocular-Aura" <<<"$info"; then
      echo "refusing: no attached device named Audiocular-Aura" >&2
      echo "$info" >&2
      exit 3
    fi

    case "$mode" in
      dry) exec ${lib.getExe dacPeq} apply --vid 0x3302 --pid 0x43C9 --dry-run "$preset" ;;
      ram) exec ${lib.getExe dacPeq} apply --vid 0x3302 --pid 0x43C9 "$preset" ;;
      flash) exec ${lib.getExe dacPeq} flash --vid 0x3302 --pid 0x43C9 --yes "$preset" ;;
    esac
  '';
in {
  options.devices.audiocular.aura = {
    enable = lib.mkEnableOption "Audiocular Aura profile, applied manually over USB";

    eq = {
      preamp = lib.mkOption {
        type = lib.types.numbers.between (-12) 12;
        default = 0;
        description = "Global preamp in dB.";
      };
      bands = lib.mkOption {
        type = lib.types.listOf bandType;
        default = [];
        description = "Parametric bands. The Aura has 10.";
      };
    };
  };

  config = lib.mkIf (cfg.enable && hostPlatform.isDarwin) {
    assertions = [
      {
        assertion = config.hostSpec.hostName == "L1";
        message = "devices.audiocular.aura is wired to L1 only";
      }
      {
        assertion = lib.length cfg.eq.bands <= 10;
        message = "devices.audiocular.aura.eq.bands: the Aura has 10 bands, got ${toString (lib.length cfg.eq.bands)}";
      }
    ];

    home.packages = [dacPeq apply];
    xdg.configFile."audiocular/aura.json".source = preset;
  };
}
