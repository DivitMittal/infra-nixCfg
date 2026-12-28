# hosts/nixos/MON1/{monitoring,status}.nix through stub options: full NixOS evaluation
# needs the private input and belongs on Actions.
{lib}: let
  inherit (lib) mkOption types;
  anything = default:
    mkOption {
      type = types.anything;
      inherit default;
    };

  mkProgram = name: {
    outPath = "/test/${name}";
    meta.mainProgram = name;
  };

  inherit (lib.evalModules {
    specialArgs = {
      inputs.infra-nixCfg-secrets = "/nonexistent";
      pkgs =
        lib.genAttrs ["coreutils" "curl" "darkhttpd" "gnused" "jq" "openssl"] mkProgram
        // {
          writeText = _: text: text;
          writeShellApplication = {name, ...}: mkProgram name;
        };
    };
    modules = [
      ../hosts/nixos/MON1/monitoring.nix
      ../hosts/nixos/MON1/status.nix
      {
        options = {
          services = {
            grafana = anything {};
            prometheus = {
              enable = anything false;
              port = anything 9090;
              retentionTime = anything "";
              globalConfig = anything {};
              exporters = anything {};
              rules = mkOption {type = types.listOf types.str;};
              scrapeConfigs = anything [];
            };
          };
          age = anything {};
          environment = anything {};
          systemd = {
            services = anything {};
            timers = anything {};
            tmpfiles = anything {};
          };
          users = anything {};
          networking.firewall = {
            enable = anything true;
            allowedTCPPorts = anything [];
            interfaces = anything {};
          };
        };
      }
    ];
  }) config;

  inherit (lib.head (builtins.fromJSON (lib.concatStrings config.services.prometheus.rules)).groups) rules;
  recorded = lib.filter (r: r ? record) rules;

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
      http = ["http://192.168.2.1" "http://192.168.2.2" "http://192.168.2.3:8123" "http://T3.lan:31200" "https://www.qezta.com" "https://divit.qezta.com"];
    };
  };

  testProbesGoThroughBlackbox = {
    expr = map (job: (lib.last jobs.${job}.relabel_configs).replacement) ["ping" "http"];
    expected = ["localhost:9115" "localhost:9115"];
  };

  testEveryCheckIsRecordedOnce = {
    expr = map (r: r.labels.check) recorded;
    expected = names;
  };

  # A failed blackbox scrape leaves no probe_success, and must read as down.
  testProbeWithoutResultCountsAsDown = {
    inherit ((lib.findFirst (r: r.labels.check == "router") null recorded)) expr;
    expected = ''probe_success{job="ping",instance="192.168.2.1"} or up{job="ping",instance="192.168.2.1"} * 0'';
  };

  # Without the topic secret the page still works and nothing tries to send.
  testNothingIsSentWithoutATopic = {
    expr = lib.attrNames config.systemd.timers;
    expected = ["fleet-screen" "fleet-status"];
  };

  # The panel has 30 rows (console.nix). Beside the checks: two lines per list, the
  # verdict, a blank, the login hint, the stale warning and the row the cursor ends on.
  testPageFitsThePanel = {
    expr = lib.length names + 2 * lib.length (lib.attrNames checks) + 5 <= 30;
    expected = true;
  };
}
