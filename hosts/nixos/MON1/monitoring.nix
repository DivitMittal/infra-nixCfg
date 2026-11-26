# Light monitoring stack sized for the S100's 2 GiB: Prometheus + blackbox
# probes + Grafana. The heavier log/trace pieces (Loki/Tempo, PR #36) are
# meant for T3 instead.
#
# The built-in panel is not a desktop. tty1 draws a text board from the local
# Prometheus so the lid shows the same nodes and probes Grafana would. Login
# stays on tty2. A browser kiosk would compete with Prometheus for 2 GiB.
#
# Coverage limits worth knowing:
#   - S1 (TP-Link TL-SG105E "Easy Smart") has no SNMP, so it is only
#     ping/HTTP-probed, not scraped for port counters.
#   - The unmanaged switch can't be monitored at all; it shows up indirectly,
#     through probes of whatever is plugged into it.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # T1's host address is static (hosts/nixos/T1/router-vm.nix). The others
  # take DHCP leases from the router, whose dnsmasq answers for `<host>.lan`.
  # `name` is what the local panel prints; `address` is the Prometheus instance.
  nodeTargets = [
    {
      name = "T1";
      address = "192.168.2.3:9100";
    }
    {
      name = "T2";
      address = "T2.lan:9100";
    }
    {
      name = "T3";
      address = "T3.lan:9100";
    }
    {
      name = "MON1";
      address = "localhost:9100";
    }
  ];

  pingTargets = [
    {
      name = "router";
      address = "192.168.2.1";
    }
    {
      name = "S1";
      address = "192.168.2.2";
    }
    {
      name = "internet";
      address = "1.1.1.1";
    }
    {
      name = "internet";
      address = "8.8.8.8";
    }
  ];

  httpTargets = [
    {
      name = "LuCI";
      address = "http://192.168.2.1";
    }
    {
      name = "S1 web";
      address = "http://192.168.2.2";
    }
    {
      name = "RSSHub";
      address = "http://T3.lan:31200";
    }
  ];

  addresses = items: map (t: t.address) items;
  probeTargets = pingTargets ++ httpTargets;

  # Probe through blackbox: the probed address goes in as a URL parameter and
  # the exporter itself is what Prometheus actually connects to.
  blackboxJob = name: module: targets: {
    job_name = name;
    metrics_path = "/probe";
    params.module = [module];
    static_configs = [{inherit targets;}];
    relabel_configs = [
      {
        source_labels = ["__address__"];
        target_label = "__param_target";
      }
      {
        source_labels = ["__param_target"];
        target_label = "instance";
      }
      {
        target_label = "__address__";
        replacement = "localhost:${toString config.services.prometheus.exporters.blackbox.port}";
      }
    ];
  };

  grafanaSecretDir = "/var/lib/grafana-secrets";

  # Addresses are static literals, so embedding them in double quotes is safe.
  bashAssign = items: prefix: ''
    declare -A ${prefix}_NAME=(
      ${lib.concatMapStringsSep "\n  " (t: ''["${t.address}"]="${t.name}"'') items}
    )
    ${prefix}_ORDER=(
      ${lib.concatMapStringsSep "\n  " (t: ''"${t.address}"'') items}
    )
  '';
in {
  services.prometheus = {
    enable = true;
    port = 9090;
    retentionTime = "30d";
    globalConfig.scrape_interval = "30s";

    exporters.blackbox = {
      enable = true;
      port = 9115;
      configFile = pkgs.writeText "blackbox.yml" (builtins.toJSON {
        modules = {
          icmp = {
            prober = "icmp";
            timeout = "5s";
          };
          http_2xx = {
            prober = "http";
            timeout = "5s";
          };
        };
      });
    };

    scrapeConfigs = [
      {
        job_name = "node";
        static_configs = [{targets = addresses nodeTargets;}];
      }
      (blackboxJob "ping" "icmp" (addresses pingTargets))
      (blackboxJob "http" "http_2xx" (addresses httpTargets))
    ];
  };

  # Neither secret may live in the repo or the Nix store, so both are
  # generated on the box on first start and read back by Grafana at runtime.
  # Admin password: `sudo cat /var/lib/grafana-secrets/admin-password`.
  systemd.services.grafana-secrets = {
    description = "Generate Grafana's secret key and admin password";
    wantedBy = ["grafana.service"];
    before = ["grafana.service"];
    serviceConfig.Type = "oneshot";
    path = [pkgs.openssl pkgs.coreutils];
    script = ''
      install -d -m 0700 -o grafana -g grafana ${grafanaSecretDir}
      for f in secret-key admin-password; do
        if [ ! -s ${grafanaSecretDir}/$f ]; then
          openssl rand -hex 24 > ${grafanaSecretDir}/$f
          chown grafana:grafana ${grafanaSecretDir}/$f
          chmod 0400 ${grafanaSecretDir}/$f
        fi
      done
    '';
  };

  services.grafana = {
    enable = true;
    settings = {
      server = {
        http_addr = "0.0.0.0";
        http_port = 3000;
      };
      security = {
        secret_key = "$__file{${grafanaSecretDir}/secret-key}";
        admin_password = "$__file{${grafanaSecretDir}/admin-password}";
      };
      analytics.reporting_enabled = false;
    };
    provision.datasources.settings.datasources = [
      {
        name = "Prometheus";
        type = "prometheus";
        url = "http://localhost:${toString config.services.prometheus.port}";
        isDefault = true;
      }
    ];
  };

  # tty1 is the status board. Masking this instance leaves tty2-tty6 on getty@.
  systemd.services."getty@tty1".enable = false;

  systemd.services.mon1-status = {
    description = "Draw homelab status on MON1's local panel";
    wantedBy = ["multi-user.target"];
    after = [
      "mon1-console-display.service"
      "prometheus.service"
    ];
    wants = ["mon1-console-display.service"];
    unitConfig.Conflicts = "getty@tty1.service";
    path = [
      pkgs.coreutils
      pkgs.curl
      pkgs.jq
      pkgs.gawk
      pkgs.kbd
      pkgs.util-linux
    ];
    serviceConfig = {
      Type = "simple";
      TTYPath = "/dev/tty1";
      TTYReset = true;
      TTYVHangup = true;
      TTYVTDisallocate = true;
      StandardInput = "tty";
      StandardOutput = "tty";
      StandardError = "journal";
      Restart = "always";
      RestartSec = 2;
      RuntimeDirectory = "mon1-status";
      # Lose to Prometheus if the 2 GiB box is out of memory.
      OOMScoreAdjust = "200";
    };
    script = ''
      ${bashAssign nodeTargets "NODE"}
      ${bashAssign probeTargets "PROBE"}

      export TERM=linux
      prom="http://127.0.0.1:${toString config.services.prometheus.port}"
      rundir="/run/mon1-status"
      rst=$'\033[0m'
      red=$'\033[31m'
      grn=$'\033[32m'
      yel=$'\033[33m'
      rev=$'\033[41;97m'

      printf '\033[?25l'
      chvt 1 || true
      stty -echo -icanon 2>/dev/null || true

      wake_panel() {
        if [[ -w /sys/class/graphics/fb0/blank ]]; then
          printf '0' > /sys/class/graphics/fb0/blank || true
        fi
        setterm --term linux --blank 0 < /dev/tty1 > /dev/tty1 || true
      }

      lookup() {
        local file="$1" instance="$2"
        [[ -f "$file" ]] || return 0
        jq -r --arg i "$instance" '
          [ .data.result[]? | select(.metric.instance == $i) | .value[1] ] | first // ""
        ' "$file" 2>/dev/null || true
      }

      is_ok() {
        awk -v v="$1" 'BEGIN { exit !(v != "" && v+0 == 1) }'
      }

      pct() {
        awk -v v="$1" 'BEGIN {
          if (v !~ /^[-+]?[0-9]*\.?[0-9]+([eE][-+]?[0-9]+)?$/) { printf "%4s", "-"; exit }
          if (v < 0) v = 0
          if (v > 999) v = 999
          printf "%3.0f%%", v
        }'
      }

      paint() {
        local text="$1"
        printf '%s\033[K\n' "$text"
      }

      state_word() {
        local value="$1" ok_word="$2" bad_word="$3"
        if [[ -z "$value" ]]; then
          printf '%s%-4s%s' "$yel" "WAIT" "$rst"
        elif is_ok "$value"; then
          printf '%s%-4s%s' "$grn" "$ok_word" "$rst"
        else
          printf '%s%-4s%s' "$red" "$bad_word" "$rst"
        fi
      }

      fetch() {
        local name="$1" query="$2"
        curl -fsS --max-time 4 -G "$prom/api/v1/query" \
          --data-urlencode "query=$query" \
          -o "$rundir/$name.json" \
          || rm -f "$rundir/$name.json"
      }

      wake_panel
      while true; do
        wake_panel
        failures=0
        waiting=0
        printf '\033[H'

        if ! curl -fsS --max-time 3 "$prom/-/ready" -o /dev/null; then
          paint "''${rev} PROMETHEUS DOWN ''${rst}  $prom"
          paint "$(date '+%a %d %b %H:%M:%S')   login on tty2"
          paint ""
          paint "The panel has nothing to show until the local scraper answers."
          paint "Grafana on :3000 may be up but missing live data."
          printf '\033[J'
          sleep 5
          continue
        fi

        fetch up 'up{job="node"}' || true
        fetch cpu '100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[2m])))' || true
        fetch mem '100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)' || true
        fetch disk '100 * (1 - node_filesystem_avail_bytes{mountpoint="/",fstype!~"tmpfs|devtmpfs|overlay"} / node_filesystem_size_bytes{mountpoint="/",fstype!~"tmpfs|devtmpfs|overlay"})' || true
        # If the exporter cannot be scraped, show FAIL rather than WAIT.
        fetch probe 'probe_success{job=~"ping|http"} or on (job, instance) (up{job=~"ping|http"} * 0)' || true

        note() {
          local value="$1"
          if [[ -z "$value" ]]; then
            waiting=$((waiting + 1))
          elif ! is_ok "$value"; then
            failures=$((failures + 1))
          fi
        }
        for addr in "''${NODE_ORDER[@]}"; do
          note "$(lookup "$rundir/up.json" "$addr")"
        done
        for addr in "''${PROBE_ORDER[@]}"; do
          note "$(lookup "$rundir/probe.json" "$addr")"
        done

        if (( failures > 0 )); then
          paint "''${rev} ''${failures} DOWN ''${rst}                         MON1"
        elif (( waiting > 0 )); then
          paint "''${yel}WAITING''${rst}                           MON1"
        else
          paint "''${grn}ALL CLEAR''${rst}                         MON1"
        fi
        paint "$(date '+%a %d %b %H:%M:%S')   tty2 = login   :3000 grafana"
        paint ""
        paint "NODES"

        for addr in "''${NODE_ORDER[@]}"; do
          name="''${NODE_NAME[$addr]}"
          up=$(lookup "$rundir/up.json" "$addr")
          cpu=$(lookup "$rundir/cpu.json" "$addr")
          mem=$(lookup "$rundir/mem.json" "$addr")
          disk=$(lookup "$rundir/disk.json" "$addr")
          if [[ "$addr" == "localhost:9100" && -z "$mem" ]]; then
            mem=$(awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END { if (t > 0) printf "%.0f", (1 - a / t) * 100 }' /proc/meminfo || true)
          fi
          word=$(state_word "$up" "UP" "DOWN")
          paint "$(printf '  %-5s %s   cpu %s  mem %s  disk %s' "$name" "$word" "$(pct "$cpu")" "$(pct "$mem")" "$(pct "$disk")")"
        done

        paint ""
        paint "PROBES"
        for addr in "''${PROBE_ORDER[@]}"; do
          name="''${PROBE_NAME[$addr]}"
          value=$(lookup "$rundir/probe.json" "$addr")
          word=$(state_word "$value" "OK" "FAIL")
          paint "$(printf '  %-8s %-22s %s' "$name" "$addr" "$word")"
        done
        printf '\033[J'
        sleep 10
      done
    '';
  };

  # Firewall is off in the common layer; these only matter if it's enabled.
  networking.firewall.allowedTCPPorts = lib.mkIf config.networking.firewall.enable [
    3000
    config.services.prometheus.port
  ];
}
