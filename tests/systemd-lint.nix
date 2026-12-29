# common/{hosts/nixos,home}/systemd-lint.nix through stub options, so no host is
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

  homeWarningsFor = user:
    (lib.evalModules {
      specialArgs = {
        inherit inputs;
        pkgs.systemd.version = "262.2";
      };
      modules = [
        ../common/home/systemd-lint.nix
        {
          options = {
            systemd.user = anything {};
            warnings = mkOption {
              type = types.listOf types.str;
              default = [];
            };
          };
          config.systemd.user =
            {
              enable = true;
              services = {};
              sockets = {};
              timers = {};
            }
            // user;
        }
      ];
    })
    .config
    .warnings;

  unit = settings:
    {
      enable = true;
      unitConfig = {};
      aliases = [];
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

  testOrderingCyclesAreReported = {
    expr = map (lib.hasInfix "ordering cycle") (warningsFor {
      systemd.services = {
        a = service {ExecStart = "/bin/a";} // {unitConfig.After = ["b.service"];};
        b = service {ExecStart = "/bin/b";} // {unitConfig.After = ["a.service"];};
      };
    });
    expected = [true];
  };

  testSocketsOnOneAddressAreReported = {
    expr = map (lib.hasInfix "is also used by") (warningsFor {
      systemd.sockets = lib.genAttrs ["a" "b"] (_: unit {socketConfig.ListenStream = "/run/x.sock";});
    });
    expected = [true true];
  };

  ## fstrim.timer starts a service that util-linux provides.
  testPackagedServicesAreNotReportedAsMissing = {
    expr = warningsFor {systemd.timers.fstrim = unit {timerConfig.OnCalendar = "weekly";};};
    expected = [];
  };

  testHomeUnitsAreChecked = {
    expr = map (lib.hasPrefix "user bad.service: [Service] ") (homeWarningsFor {
      services = {
        bad.Service = {
          ExecStart = "/bin/true";
          RestartSec = "5 secnds";
        };
        good = {
          Unit.Documentation = [];
          Service = {
            ExecStart = "/bin/true";
            Environment = ["A=b"];
          };
          Install.WantedBy = ["default.target"];
        };
      };
    });
    expected = [true];
  };

  testHomesWithoutSystemdAreSkipped = {
    expr = homeWarningsFor {
      enable = false;
      services.bad.Service.Nope = 1;
    };
    expected = [];
  };
}
