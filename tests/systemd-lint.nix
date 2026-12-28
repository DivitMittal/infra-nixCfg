# common/hosts/nixos/systemd-lint.nix through stub options, so no host is
# evaluated.
{
  inputs,
  lib,
}: let
  inherit (lib) mkOption types;
  anything = default:
    mkOption {
      type = types.anything;
      inherit default;
    };

  warningsFor = {
    version ? "262.2",
    systemd,
  }:
    (lib.evalModules {
      specialArgs = {inherit inputs;};
      modules = [
        ../common/hosts/nixos/systemd-lint.nix
        {
          options = {
            systemd = anything {};
            warnings = mkOption {type = types.listOf types.str;};
          };
          config.systemd =
            {
              package = {inherit version;};
              services = {};
              sockets = {};
              timers = {};
              user = {
                services = {};
                sockets = {};
                timers = {};
              };
            }
            // systemd;
        }
      ];
    })
    .config
    .warnings;

  unit = settings:
    {
      enable = true;
      unitConfig = {};
    }
    // settings;
  service = serviceConfig: unit {inherit serviceConfig;};
in {
  testValidUnitsAreSilent = {
    expr = warningsFor {
      systemd = {
        services.good = service {
          ExecStart = "/bin/true";
          MemoryMax = "768M";
          ProtectHome = true;
        };
        timers.good = unit {timerConfig.OnCalendar = "hourly";};
        sockets.good = unit {socketConfig.ListenStream = "/run/good.sock";};
      };
    };
    expected = [];
  };

  testIgnoredSettingsAreReported = {
    expr = map (lib.hasPrefix "bad.service: [Service] ") (warningsFor {
      systemd.services.bad = service {
        ExecStart = "/bin/true";
        MemoryMax = "768MB";
        ProtectHoem = true;
      };
    });
    expected = [true true];
  };

  ## Units like nix-daemon.service add settings to one from a package.
  testExtendingAPackagedUnitIsNotIncomplete = {
    expr = warningsFor {
      systemd = {
        services.extended = service {MemoryMax = "1G";};
        sockets.extended = unit {socketConfig = {};};
        timers.extended = unit {timerConfig = {};};
      };
    };
    expected = [];
  };

  testExtendedUnitsStillGetTheirDirectivesChecked = {
    expr = lib.length (warningsFor {systemd.services.extended = service {MemoryMax = "1GB";};});
    expected = 1;
  };

  testDisabledUnitsAreSkipped = {
    expr = warningsFor {systemd.services.off = service {Nope = 1;} // {enable = false;};};
    expected = [];
  };

  testUnknownSystemdVersionOnlyWarns = {
    expr = lib.length (warningsFor {
      version = "999";
      systemd.services.bad = service {Nope = 1;};
    });
    expected = 1;
  };
}
