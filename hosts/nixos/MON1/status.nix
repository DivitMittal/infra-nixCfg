# Homelab status page and alerts, out of the Prometheus that already runs here:
#
#   _checks.nix → recording rules → check:up → fleet-status → static files
#              ↘ alert rules → fleet-notify → ntfy            ↘ fleet-screen → tty1
#
# Prometheus keeps the history and judges the alerts, timers run small scripts,
# and darkhttpd serves the files. No status-page server, second database or
# Alertmanager.
#
# LAN and tailnet only: http://mon1.lab.qezta.com, or /status.txt and
# /status.json there for terminals and agents. `fleet-status` on MON1 prints
# the same, and the built-in panel shows it (console.nix sets the panel up).
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  checks = import ./_checks.nix;
  prometheus = "http://localhost:${toString config.services.prometheus.port}";
  webRoot = "/run/fleet-status";

  # The ntfy topic's full URL, e.g. https://ntfy.sh/<long random name>. Until
  # the secret exists the page works and nothing is sent.
  topicRel = "/secrets/homelab/MON1-ntfy.age";
  hasTopic = builtins.pathExists (inputs.infra-nixCfg-secrets + topicRel);

  # 1 up, 0 down, one series per check. A failed blackbox scrape has no
  # probe_success, only up == 0, and still has to count as down.
  upExpr = kind: address: let
    selector = ''{job="${kind}",instance="${address}"}'';
  in
    if kind == "node"
    then "up${selector}"
    else "probe_success${selector} or up${selector} * 0";

  recordChecks = lib.concatLists (lib.mapAttrsToList (kind:
      map (check: {
        record = "check:up";
        expr = upExpr kind check.address;
        labels = {
          check = check.name;
          inherit kind;
        };
      }))
    checks);

  # Adds the host's name from the table to a node_exporter expression.
  named = expr: ''(${expr}) * on (instance) group_left (check) check:up{kind="node"}'';

  # fleet-notify tells alerts apart by summary, so keep readings that move
  # (percentages, durations) out of it.
  alert = name: duration: expr: summary: {
    alert = name;
    inherit expr;
    for = duration;
    annotations = {inherit summary;};
  };

  fleetStatus = pkgs.writeShellApplication {
    name = "fleet-status";
    runtimeInputs = [pkgs.coreutils pkgs.curl pkgs.jq];
    text = builtins.readFile ../../../utils/fleet_status.sh;
  };
  fleetNotify = pkgs.writeShellApplication {
    name = "fleet-notify";
    runtimeInputs = [pkgs.coreutils pkgs.curl pkgs.gnused pkgs.jq];
    text = builtins.readFile ../../../utils/fleet_notify.sh;
  };
  fleetScreen = pkgs.writeShellApplication {
    name = "fleet-screen";
    runtimeInputs = [pkgs.coreutils pkgs.gnused];
    text = builtins.readFile ../../../utils/fleet_screen.sh;
  };

  sandbox = {
    Type = "oneshot";
    User = "fleet-status";
    Group = "fleet-status";
    CapabilityBoundingSet = "";
    NoNewPrivileges = true;
    PrivateDevices = true;
    PrivateTmp = true;
    ProtectHome = true;
    ProtectSystem = "strict";
    RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
  };
  everyMinute = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnCalendar = "minutely";
      AccuracySec = "10s";
    };
  };
in {
  services.prometheus.rules = [
    (builtins.toJSON {
      groups = [
        {
          name = "checks";
          interval = "1m";
          rules =
            recordChecks
            ++ [
              (alert "CheckDown" "5m" "check:up == 0" "{{ $labels.check }} is down")
              (alert "DiskFull" "15m"
                (named ''node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"}'' + " < 0.10")
                "{{ $labels.check }} has under 10% disk left")
              (alert "UnitFailed" "10m"
                (named ''node_systemd_unit_state{state="failed"}'' + " == 1")
                "{{ $labels.name }} failed on {{ $labels.check }}")
            ];
        }
      ];
    })
  ];

  users.users.fleet-status = {
    isSystemUser = true;
    group = "fleet-status";
  };
  users.groups.fleet-status = {};
  systemd.tmpfiles.rules = ["d ${webRoot} 0755 fleet-status fleet-status -"];

  environment.systemPackages = [fleetStatus];
  environment.sessionVariables.FLEET_PROMETHEUS = prometheus;

  systemd.services.fleet-status = {
    description = "Render the homelab status page";
    after = ["prometheus.service"];
    environment.FLEET_PROMETHEUS = prometheus;
    path = [fleetStatus];
    serviceConfig = sandbox // {ReadWritePaths = [webRoot];};
    # Exit status 1 is a page with something down on it, not a failed run. When
    # a run does fail, the last page stays up; it shows the time it was made.
    script = ''
      cd ${webRoot}
      fleet-status json > .status.json || [ $? -eq 1 ]
      fleet-status text - < .status.json > .status.txt || [ $? -eq 1 ]
      fleet-status html - < .status.json > .index.html || [ $? -eq 1 ]
      for page in status.json status.txt index.html; do
        mv ".$page" "$page"
      done
    '';
  };
  systemd.timers.fleet-status = everyMinute;

  # Its own timer, so the panel can say that the page has gone stale when
  # fleet-status fails or hangs.
  systemd.services.fleet-screen = {
    description = "Draw the homelab status page on the built-in panel";
    after = ["systemd-vconsole-setup.service" "getty@tty1.service"];
    # console.nix masks that login, but a deploy leaves a running one alone.
    conflicts = ["getty@tty1.service"];
    serviceConfig =
      sandbox
      // {
        ExecStart = "${lib.getExe fleetScreen} ${webRoot}/status.txt";
        TTYPath = "/dev/tty1";
        DeviceAllow = "/dev/tty1 rw"; # PrivateDevices denies it otherwise
        StandardOutput = "tty";
        StandardError = "journal";
      };
  };
  systemd.timers.fleet-screen = lib.recursiveUpdate everyMinute {
    timerConfig.OnCalendar = "*:*:30";
  };

  age.secrets = lib.mkIf hasTopic {
    "homelab/MON1-ntfy" = {
      file = inputs.infra-nixCfg-secrets + topicRel;
      owner = "fleet-status";
      mode = "0400";
    };
  };

  systemd.services.fleet-notify = lib.mkIf hasTopic {
    description = "Send alert changes and MON1's heartbeat to ntfy";
    after = ["prometheus.service" "network-online.target"];
    wants = ["network-online.target"];
    environment = {
      FLEET_PROMETHEUS = prometheus;
      NTFY_URL_FILE = config.age.secrets."homelab/MON1-ntfy".path;
    };
    serviceConfig =
      sandbox
      // {
        ExecStart = lib.getExe fleetNotify;
        StateDirectory = "fleet-notify";
      };
  };
  systemd.timers.fleet-notify = lib.mkIf hasTopic everyMinute;

  # Not services.darkhttpd: with IPv6 enabled that module always passes --ipv6,
  # which rejects the IPv4 addresses this LAN uses.
  systemd.services.fleet-status-web = {
    description = "Serve the homelab status page";
    wantedBy = ["multi-user.target"];
    after = ["network.target"];
    serviceConfig = {
      ExecStart = "${lib.getExe pkgs.darkhttpd} ${webRoot} --port 80 --addr 0.0.0.0 --no-server-id --no-listing";
      Restart = "on-failure";
      DynamicUser = true;
      AmbientCapabilities = ["CAP_NET_BIND_SERVICE"];
      CapabilityBoundingSet = ["CAP_NET_BIND_SERVICE"];
      ProtectHome = true;
      ProtectSystem = "strict";
    };
  };
  networking.firewall.interfaces.enp1s0.allowedTCPPorts = [80];
}
