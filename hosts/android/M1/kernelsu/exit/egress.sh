#!/system/bin/sh
# egress [status [--json]|check|off|PROVIDER]: pick the phone's exit. The choice survives
# a reboot. The module's WebUI (webui.html) runs these same commands.
#   PROVIDER  every app leaves through it, except as listed in common/egress/split.nix. If the
#             tunnel stops, app traffic is refused rather than sent in the clear.
#   check     the address and country that websites see, asked through the exit.
#   off       only pinned apps use a tunnel. Nothing is refused.
# Tailnet, LAN, system services and root daemons never enter the tunnel.
#
# Policy rules (IPv4 and IPv6). sing-box adds its own from 9000 up:
#   8980  direct apps skip to 9600
#   8990  apps' and netd's DNS goes into the TUN, even to a resolver on the LAN
#   8991  ... or nowhere, while there is no TUN
#   9500  app traffic sing-box did not take: LAN and tailnet pass, the rest is refused
#   9600  landing point for 8980
umask 077
PATH=/system/bin:$PATH
MODDIR=/data/adb/modules/m1_exit
STATE=/data/adb/m1-exit
DEV=m1exit
DNS_TABLE=2053
GUARD_TABLE=2054
UIDS="@appUids@ @dnsUid@-@dnsUid@"

die() {
  echo "egress: $1" >&2
  exit 1
}

provisioned() { [ -f "$STATE/$1.json" ]; }

choice() {
  if [ -f "$STATE/choice" ]; then cat "$STATE/choice"; else echo off; fi
}

running() {
  pid=$(cat "$STATE/supervisor.pid" 2>/dev/null) || return 1
  grep -q m1_exit "/proc/$pid/cmdline" 2>/dev/null
}

# sing-box arguments for mode $1. A provider's fragments need its endpoint.
args() {
  exits=direct
  for p in @providers@; do
    provisioned "$p" || continue
    case " $1 @routed@ " in
    *" $p "*)
      exits="$exits $p"
      printf '%s' " -c $STATE/$p.json -c $MODDIR/config/provider-$p.json"
      ;;
    esac
  done
  for file in base "mode-$1"; do printf '%s' " -c $MODDIR/config/$file.json"; done
  for p in $exits; do
    for file in "$MODDIR"/config/route-*-"$p".json; do
      [ ! -f "$file" ] || printf '%s' " -c $file"
    done
  done
}

# Does mode $1 need sing-box at all?
needed() {
  [ "$1" = off ] || return 0
  # shellcheck disable=SC2043 # the list is substituted at build time
  for p in @pinned@; do provisioned "$p" && return 0; done
  return 1
}

guard_down() {
  for f in -4 -6; do
    for pref in 8980 8990 8991 9500 9600; do
      while ip $f rule del pref $pref 2>/dev/null; do :; done
    done
    ip $f route flush table $GUARD_TABLE 2>/dev/null
  done
}

guard_up() {
  guard_down
  for f in -4 -6; do
    if [ $f = -4 ]; then local="@local4@"; else local="@local6@"; fi
    for net in $local; do ip $f route add throw "$net" table $GUARD_TABLE || return 1; done
    ip $f route add unreachable default table $GUARD_TABLE || return 1
    ip $f rule add pref 9600 nop || return 1
    for app in @direct@; do
      # packages.list: NAME UID ...
      uid=$(grep "^$app " /data/system/packages.list | cut -d ' ' -f 2)
      [ -z "$uid" ] || ip $f rule add pref 8980 uidrange "$uid-$uid" goto 9600 || return 1
    done
    for range in $UIDS; do
      # UDP and TCP by number: Android has no /etc/protocols.
      for proto in 17 6; do
        ip $f rule add pref 8990 uidrange "$range" ipproto $proto dport 53 lookup $DNS_TABLE || return 1
        ip $f rule add pref 8991 uidrange "$range" ipproto $proto dport 53 unreachable || return 1
      done
      ip $f rule add pref 9500 uidrange "$range" lookup $GUARD_TABLE || return 1
    done
  done
}

# Wait for the TUN and for sing-box's rules, whose IPv6 half comes last. The DNS
# table's only route dies with the TUN, so add it for every new one.
ready() {
  n=0
  until ip link show up dev $DEV 2>/dev/null | grep -q $DEV && ip -6 rule | grep -q 'lookup 2022'; do
    n=$((n + 1))
    [ $n -lt 100 ] || return 1
    sleep 0.1
  done
  ip -4 route replace default dev $DEV table $DNS_TABLE
  ip -6 route replace default dev $DEV table $DNS_TABLE
}

# A killed sing-box leaves its rules behind, and the next one fails on them.
sweep() {
  for f in -4 -6; do
    for pref in 9000 9001 9002 9003 9010; do
      while ip $f rule del pref $pref 2>/dev/null; do :; done
    done
    ip $f route flush table 2022 2>/dev/null
  done
}

# Keeps sing-box up. Runs until `stop`.
supervise() {
  mode=$(choice)
  echo $$ >"$STATE/supervisor.pid"
  core=
  trap 'kill $core 2>/dev/null; wait $core; exit 0' TERM
  while :; do
    sweep
    # shellcheck disable=SC2046
    "$MODDIR/sing-box" run -D "$STATE" $(args "$mode") >"$STATE/sing-box.log" 2>&1 &
    core=$!
    ready
    wait $core
    sleep 2
  done
}

stop() {
  running || return 0
  kill "$pid"
  n=0
  while running; do
    n=$((n + 1))
    if [ $n -ge 50 ]; then
      kill -9 "$pid"
      break
    fi
    sleep 0.1
  done
  rm -f "$STATE/supervisor.pid"
}

start() {
  mode=$(choice)
  needed "$mode" || return 0
  setsid "$MODDIR/egress" supervise </dev/null >/dev/null 2>&1 &
}

switch() {
  if [ "$1" != off ]; then
    provisioned "$1" || die "$1 has no profile on this phone (nix run .#m1-exit-provision)"
  fi
  if needed "$1"; then
    # shellcheck disable=SC2046
    "$MODDIR/sing-box" check $(args "$1") || die "sing-box rejects the $1 config; nothing changed"
  fi
  # Refuse app traffic first, so nothing leaks between the two tunnels.
  if [ "$1" != off ] && ! guard_up; then
    guard_down
    die "could not add the policy rules; nothing changed"
  fi
  stop
  echo "$1" >"$STATE/choice"
  [ "$1" != off ] || guard_down
  start
  if ! needed "$1"; then
    echo off
    return
  fi
  ready || die "$1 is chosen, but the tunnel did not start. See $STATE/sing-box.log"
  status
}

status() {
  mode=$(choice)
  if ! needed "$mode" || { running && ip link show $DEV >/dev/null 2>&1; }; then
    echo "$mode"
  elif [ "$mode" = off ]; then
    echo "off (pinned apps have no tunnel)"
  else
    echo "$mode (down: app traffic is refused)"
    return 1
  fi
}

json() {
  if text=$(status); then ok=true; else ok=false; fi
  profiles=
  for p in @providers@; do
    ! provisioned "$p" || profiles="$profiles${profiles:+,}\"$p\""
  done
  printf '{"choice":"%s","ok":%s,"status":"%s","profiles":[%s]}\n' "$(choice)" $ok "$text" "$profiles"
}

# Root stays out of the tunnel by default, so name the TUN.
check() {
  via=
  [ "$(choice)" = off ] || via="--interface $DEV"
  # shellcheck disable=SC2086
  trace=$(curl -sSf -m 8 $via https://1.1.1.1/cdn-cgi/trace) || return 1
  echo "$(echo "$trace" | sed -n 's/^ip=//p') $(echo "$trace" | sed -n 's/^loc=//p')"
}

[ "$(id -u)" = 0 ] || die "needs root"
mkdir -p "$STATE"
cd "$STATE" || exit 1

case ${1:-status} in
status) if [ "$2" = --json ]; then json; else status; fi ;;
check) check ;;
off) switch off ;;
-h | --help) echo "usage: egress [status [--json]|check|off|$(echo @providers@ | tr ' ' '|')]" ;;
boot)
  # Before Android finishes booting, so apps cannot get out first.
  if [ "$(choice)" != off ]; then guard_up; fi
  until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
  start
  ;;
supervise) supervise ;;
*)
  # shellcheck disable=SC2194 # the list is substituted at build time
  case " @providers@ " in
  *" $1 "*) switch "$1" ;;
  *) die "unknown exit $1. Known: @providers@ off" ;;
  esac
  ;;
esac
