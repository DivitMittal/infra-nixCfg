# hosts/nixos/MON1/monitoring.nix through stub options: full NixOS evaluation
# needs the private input and belongs on Actions.
{lib}: let
  inherit (lib) mkOption types;
  anything = default:
    mkOption {
      type = types.anything;
      inherit default;
    };

  inherit (lib.evalModules {
    specialArgs.pkgs = {
      writeText = _: text: text;
      openssl = "/test/openssl";
      coreutils = "/test/coreutils";
    };
    modules = [
      ../hosts/nixos/MON1/monitoring.nix
      {
        options = {
          services.prometheus = anything {};
          services.grafana = anything {};
          systemd.services = anything {};
          networking.firewall = {
            enable = anything true;
            allowedTCPPorts = anything [];
          };
        };
      }
    ];
  }) config;

  checks = import ../hosts/nixos/MON1/_checks.nix;
  names = map (c: c.name) (lib.concatLists (lib.attrValues checks));
  jobs = lib.listToAttrs (map (j: lib.nameValuePair j.job_name j) config.services.prometheus.scrapeConfigs);
  targetsOf = job: lib.concatMap (s: s.targets) jobs.${job}.static_configs;
in {
  testCheckNamesAreUnique = {
    expr = lib.unique names;
    expected = names;
  };

  testEveryListHasAJob = {
    expr = lib.subtractLists (lib.attrNames jobs) (lib.attrNames checks);
    expected = [];
  };

  # Written out rather than read from the table: a changed address starts a new
  # series and orphans the history, so it should be a visible diff here too.
  testTargets = {
    expr = lib.genAttrs ["node" "ping" "http"] targetsOf;
    expected = {
      node = ["192.168.2.3:9100" "T2.lan:9100" "T3.lan:9100" "localhost:9100"];
      ping = ["192.168.2.1" "192.168.2.2" "1.1.1.1" "8.8.8.8"];
      http = ["http://192.168.2.1" "http://192.168.2.2" "http://192.168.2.3:8123" "http://T3.lan:31200"];
    };
  };

  testProbesGoThroughBlackbox = {
    expr = map (job: (lib.last jobs.${job}.relabel_configs).replacement) ["ping" "http"];
    expected = ["localhost:9115" "localhost:9115"];
  };
}
