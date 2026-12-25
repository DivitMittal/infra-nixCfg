#!/usr/bin/env bash
# egress [status|off|NAME]: pick this Mac's exit. Installed by
# modules/hosts/darwin/egress.nix, which also declares the launchd job that runs
# sing-box and sets:
#   EGRESS_TUNNELS  "NAME=PROFILE[:PRIVATE_KEY_FILE] ..."
#   EGRESS_ROUTED   providers that common/egress/split.nix pins something to
#   EGRESS_CONFIG   directory of sing-box fragments
#   EGRESS_JOB      launchd label
#   EGRESS_TUN      interface name
# The LAN and the tailnet keep their own routes. If sing-box dies, launchd restarts
# it; until then traffic leaves in the clear.
set -euo pipefail

run=${EGRESS_RUN_DIR:-/var/run/egress}
db=${EGRESS_DB_DIR:-/var/db/egress}
job=system/$EGRESS_JOB

die() {
  printf 'egress: %s\n' "$1" >&2
  exit 1
}

names() {
  local t
  for t in $EGRESS_TUNNELS; do printf '%s ' "${t%%=*}"; done
}

choice() { cat "$run/choice" 2>/dev/null || echo off; }

is_up() { ifconfig "$EGRESS_TUN" >/dev/null 2>&1; }

# wait_for up|gone
wait_for() {
  local tries=100
  while is_up && [ "$1" = gone ] || { ! is_up && [ "$1" = up ]; }; do
    tries=$((tries - 1))
    [ "$tries" -gt 0 ] || return 1
    sleep 0.1
  done
}

status() {
  local now
  now=$(choice)
  if [ "$now" = off ] || is_up; then
    printf '%s\n' "$now"
  else
    printf '%s (down: traffic is not tunneled)\n' "$now"
    return 1
  fi
}

# Collect the fragments for exit $1 in directory $2, with the endpoints that hold keys.
render() {
  local tunnel name source profile key exits=direct exit file
  for tunnel in $EGRESS_TUNNELS; do
    name=${tunnel%%=*} source=${tunnel#*=}
    case " $1 $EGRESS_ROUTED " in *" $name "*) ;; *) continue ;; esac
    profile=${source%%:*} key=
    [ "$source" = "$profile" ] || key=${source#*:}
    egress-endpoint "$name" "$profile" ${key:+"$key"} >"$2/endpoint-$name.json" || return
    cp "$EGRESS_CONFIG/provider-$name.json" "$2" || return
    exits+=" $name"
  done
  cp "$EGRESS_CONFIG/base.json" "$EGRESS_CONFIG/mode-$1.json" "$2" || return
  for exit in $exits; do
    for file in "$EGRESS_CONFIG"/route-*-"$exit".json; do
      [ ! -f "$file" ] || cp "$file" "$2" || return
    done
  done
  sing-box check -C "$2"
}

services() {
  # The first line is a legend, and * marks a disabled service.
  networksetup -listallnetworkservices | tail -n +2 | sed 's/^\*//'
}

# Every service's DNS goes to an address inside the TUN, where sing-box answers. A
# LAN resolver would be reached directly and see each lookup. A public one, like
# 1.1.1.1, makes Chromium switch to its own encrypted DNS and hide the lookups that
# split routing goes by.
set_dns() {
  local service servers
  if [ ! -f "$db/dns" ]; then
    services | while IFS= read -r service; do
      servers=$(networksetup -getdnsservers "$service" </dev/null)
      # "There aren't any DNS Servers set on Wi-Fi."
      case "$servers" in *' '*) servers=Empty ;; esac
      printf '%s\t%s\n' "$service" "${servers//$'\n'/ }"
    done >"$db/dns.new"
    mv "$db/dns.new" "$db/dns"
  fi
  services | while IFS= read -r service; do
    networksetup -setdnsservers "$service" 198.18.0.2 2001:2::2 </dev/null
  done
}

restore_dns() {
  local service servers failed=
  [ -f "$db/dns" ] || return 0
  while IFS=$'\t' read -r service servers; do
    # shellcheck disable=SC2086 # one argument per server
    networksetup -setdnsservers "$service" $servers </dev/null || failed=1
  done <"$db/dns"
  rm "$db/dns"
  [ -z "$failed" ] || printf 'egress: check the DNS servers in System Settings; one was not put back\n' >&2
}

# Without $run/config, launchd leaves the job stopped.
stop() {
  rm -rf "$run/config"
  launchctl kill TERM "$job" 2>/dev/null || true
  wait_for gone || die "sing-box did not stop"
}

switch() {
  local want=$1 new
  [ "$(id -u)" = 0 ] || exec sudo -- "$0" "$want"
  mkdir -p "$run" "$db"
  chmod 755 "$run"
  chmod 700 "$db"
  if [ "$want" != off ]; then
    new=$(mktemp -d "$run/new.XXXXXX")
    # shellcheck disable=SC2064
    trap "rm -rf '$new'" EXIT
    render "$want" "$new" || die "could not build the $want config; nothing changed"
  fi
  stop
  if [ "$want" = off ]; then
    rm -f "$run/choice"
    restore_dns
  else
    mv "$new" "$run/config"
    (umask 022 && printf '%s\n' "$want" >"$run/choice")
    # launchd may have noticed the directory first, which kickstart calls an error.
    launchctl kickstart "$job" >/dev/null 2>&1 || true
    wait_for up || die "$want is chosen, but sing-box did not start. See /var/log/egress.log"
    set_dns
  fi
  status
}

umask 077
want=${1:-status}
case "$want" in
status) status ;;
off) switch off ;;
-h | --help) printf 'usage: egress [status|off|NAME]\nNAME: %s\n' "$(names)" ;;
# The launchd job. macOS empties /var/run at boot, so the Mac starts with no tunnel;
# put back DNS servers that were still replaced when it went down.
run)
  if [ -d "$run/config" ]; then exec sing-box run -C "$run/config"; fi
  restore_dns
  ;;
*)
  case " $(names)" in
  *" $want "*) switch "$want" ;;
  *) die "no tunnel named $want on this host. Declared: $(names)" ;;
  esac
  ;;
esac
