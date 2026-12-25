## Declarative pmset + nvram policy for L1, plus a fast `l1-drift` audit CLI
## that checks live system state against L1's declared configuration and flags
## launchd respawn loops before they waste CPU silently.
##
## ASL1 imports this directory too; gated to L1.
{
  config,
  lib,
  pkgs,
  ...
}: let
  pmset = "/usr/bin/pmset";
  nvram = "/usr/sbin/nvram";
  sysctl = "/usr/sbin/sysctl";
  mount = "/sbin/mount";
  launchctl = "/bin/launchctl";
  defaults = "/usr/bin/defaults";
  user = config.system.primaryUser;

  # Target values shared by both enforcement (postActivation) and l1-drift.
  driftChecker = pkgs.writeShellScriptBin "l1-drift" ''
    set -u
    strict=0
    if [[ "''${1:-}" == "--strict" ]]; then
      strict=1
    fi

    drifts=0
    check() {
      local label="$1" expected="$2" actual="$3"
      if [[ "$actual" == "$expected" ]]; then
        printf '  OK    %-44s %s\n' "$label" "$actual"
      else
        printf '  DRIFT %-44s expected=%s actual=%s\n' "$label" "$expected" "''${actual:-<unset>}"
        drifts=$((drifts + 1))
      fi
    }

    echo "l1-drift: checking live state against L1 declarations..."

    # sysctl (hosts/darwin/L1/services/sysctl.nix)
    check "sysctl debug.lowpri_throttle_enabled" "0" "$(${sysctl} -n debug.lowpri_throttle_enabled 2>/dev/null || true)"
    check "sysctl kern.maxvnodes" "524288" "$(${sysctl} -n kern.maxvnodes 2>/dev/null || true)"
    check "sysctl net.inet.tcp.sendspace" "524288" "$(${sysctl} -n net.inet.tcp.sendspace 2>/dev/null || true)"
    check "sysctl net.inet.tcp.recvspace" "524288" "$(${sysctl} -n net.inet.tcp.recvspace 2>/dev/null || true)"
    check "sysctl net.inet.tcp.delayed_ack" "0" "$(${sysctl} -n net.inet.tcp.delayed_ack 2>/dev/null || true)"

    # APFS noatime + nobrowse (hosts/darwin/L1/services/noatime.nix)
    data_mount="$(${mount} | grep -E ' on /System/Volumes/Data \(' || true)"
    if [[ "$data_mount" == *"noatime"* && "$data_mount" == *"nobrowse"* ]]; then
      check "mount /System/Volumes/Data flags" "noatime,nobrowse" "noatime,nobrowse"
    else
      check "mount /System/Volumes/Data flags" "noatime,nobrowse" "$data_mount"
    fi

    # pmset (this module)
    pm_out="$(${pmset} -g custom 2>/dev/null || true)"
    pm_val() {
      local section="$1" key="$2"
      printf '%s\n' "$pm_out" | awk -v sec="$section" -v k="$key" '
        $0 ~ "^" sec ":" { in_sec = 1; next }
        /^[A-Za-z].*:$/ { in_sec = 0 }
        in_sec && $1 == k { print $2; exit }
      '
    }
    check "pmset battery lowpowermode" "0" "$(pm_val "Battery Power" "lowpowermode")"
    check "pmset battery hibernatemode" "3" "$(pm_val "Battery Power" "hibernatemode")"
    check "pmset ac lowpowermode" "0" "$(pm_val "AC Power" "lowpowermode")"
    check "pmset ac hibernatemode" "0" "$(pm_val "AC Power" "hibernatemode")"
    check "pmset ac powernap" "0" "$(pm_val "AC Power" "powernap")"
    check "pmset ac tcpkeepalive" "0" "$(pm_val "AC Power" "tcpkeepalive")"
    check "pmset ac womp" "0" "$(pm_val "AC Power" "womp")"
    check "pmset ac lidwake" "0" "$(pm_val "AC Power" "lidwake")"
    check "pmset ac proximitywake" "0" "$(pm_val "AC Power" "proximitywake")"

    # nvram (this module)
    check "nvram AutoBoot" "%00" "$(${nvram} AutoBoot 2>/dev/null | awk '{print $2}' || true)"
    check "nvram auto-boot" "true" "$(${nvram} auto-boot 2>/dev/null | awk '{print $2}' || true)"
    check "nvram boot-args" "-v" "$(${nvram} boot-args 2>/dev/null | cut -f2- || true)"

    # UI defaults (hosts/darwin/L1/defaults/defaults.nix)
    read_user_default() {
      local domain="$1" key="$2"
      if [[ "$(/usr/bin/id -u)" == "0" ]]; then
        /usr/bin/sudo -n -u ${lib.escapeShellArg user} ${defaults} read "$domain" "$key" 2>/dev/null || true
      else
        ${defaults} read "$domain" "$key" 2>/dev/null || true
      fi
    }
    check "defaults universalaccess reduceTransparency" "1" "$(read_user_default com.apple.universalaccess reduceTransparency)"
    check "defaults universalaccess reduceMotion" "1" "$(read_user_default com.apple.universalaccess reduceMotion)"

    # Launchd respawn loop guard (flags any org.nixos / home-manager job with >= 50 runs)
    uid="$(/usr/bin/id -u ${lib.escapeShellArg user})"
    check_gui_loops() {
      local list_cmd label runs
      if [[ "$(/usr/bin/id -u)" == "0" ]]; then
        list_cmd="$(${launchctl} asuser "$uid" ${launchctl} list 2>/dev/null || true)"
      else
        list_cmd="$(${launchctl} list 2>/dev/null || true)"
      fi
      while read -r label; do
        [[ -n "$label" ]] || continue
        runs="$(${launchctl} print "gui/$uid/$label" 2>/dev/null | awk '/runs = / { print $3; exit }' || true)"
        if [[ "$runs" =~ ^[0-9]+$ && "$runs" -ge 50 ]]; then
          printf '  DRIFT %-44s runs=%s (possible respawn loop)\n' "launchd gui/$uid/$label" "$runs"
          drifts=$((drifts + 1))
        fi
      done < <(printf '%s\n' "$list_cmd" | awk '$3 ~ /^(org\.nixos\.|org\.nix-community\.home\.)/ { print $3 }')
    }
    check_gui_loops
    if [[ "$(/usr/bin/id -u)" == "0" ]]; then
      while read -r label; do
        [[ -n "$label" ]] || continue
        runs="$(${launchctl} print "system/$label" 2>/dev/null | awk '/runs = / { print $3; exit }' || true)"
        if [[ "$runs" =~ ^[0-9]+$ && "$runs" -ge 50 ]]; then
          printf '  DRIFT %-44s runs=%s (possible respawn loop)\n' "launchd system/$label" "$runs"
          drifts=$((drifts + 1))
        fi
      done < <(${launchctl} list 2>/dev/null | awk '$3 ~ /^org\.nixos\./ { print $3 }')
    fi

    # Spot-check daemon-buster targets that should not stay running
    for svc in homeenergyd replayd gamepolicyd bird siriactionsd; do
      if /usr/bin/pgrep -x "$svc" >/dev/null 2>&1; then
        printf '  DRIFT %-44s still running\n' "daemon-buster $svc"
        drifts=$((drifts + 1))
      fi
    done

    echo "l1-drift: $drifts drift(s) detected."
    if [[ "$strict" -eq 1 && "$drifts" -gt 0 ]]; then
      exit 1
    fi
    exit 0
  '';
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    environment.systemPackages = [driftChecker];

    # Enforce pmset & nvram declaratively on every `hts` so macOS updates or
    # manual toggles never drift permanently, then print the drift summary.
    system.activationScripts.postActivation.text = lib.mkMerge [
      (lib.mkAfter ''
        echo ">> power: enforcing L1 pmset and nvram policy..."
        ${pmset} -a lowpowermode 0 displaysleep 10 lidwake 0 proximitywake 0 \
          || echo "   warning: failed to apply shared pmset policy" >&2
        ${pmset} -b sleep 15 hibernatemode 3 \
          || echo "   warning: failed to apply battery pmset policy" >&2
        ${pmset} -c sleep 30 hibernatemode 0 powernap 0 tcpkeepalive 0 womp 0 \
          || echo "   warning: failed to apply AC pmset policy" >&2

        if [[ "$(${nvram} AutoBoot 2>/dev/null | awk '{print $2}' || true)" != "%00" ]]; then
          ${nvram} AutoBoot=%00 || echo "   warning: could not set nvram AutoBoot=%00" >&2
        fi
        if [[ "$(${nvram} auto-boot 2>/dev/null | awk '{print $2}' || true)" != "true" ]]; then
          ${nvram} auto-boot=true || echo "   warning: could not set nvram auto-boot=true" >&2
        fi
        if [[ "$(${nvram} boot-args 2>/dev/null | cut -f2- || true)" != "-v" ]]; then
          ${nvram} boot-args="-v" || echo "   warning: could not set nvram boot-args=-v" >&2
        fi
      '')
      # Run after all other postActivation hooks (daemon-buster, sysctl, noatime).
      (lib.mkOrder 2000 ''
        ${lib.getExe driftChecker} || true
      '')
    ];
  };
}
