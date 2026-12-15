#!/system/bin/sh
MODDIR=${0%/*}
case ${1:-boot} in
boot)
  for provider in warp proton mullvad; do
    /system/bin/sh "$0" start "$provider" &
  done
  wait
  exit 0
  ;;
stop | start | locked) ;;
*) exit 2 ;;
esac
provider=${2:-warp}
case "$provider" in
warp) CHAIN=M1_WARP PORT=@port@ PACKAGES='@warp@' ;;
proton) CHAIN=M1_PROTON PORT=19881 PACKAGES='@proton@' ;;
mullvad) CHAIN=M1_MULLVAD PORT=19883 PACKAGES='@mullvad@' ;;
*) exit 2 ;;
esac
STATE=/data/adb/m1-$provider
HEALTH_PORT=$((PORT + 1))
umask 077

rules_off() {
  for ipt in iptables ip6tables; do
    while "$ipt" -w -t nat -D OUTPUT -j "$CHAIN" 2>/dev/null; do :; done
    "$ipt" -w -t nat -F "$CHAIN" 2>/dev/null || :
    "$ipt" -w -t nat -X "$CHAIN" 2>/dev/null || :
    while "$ipt" -w -D OUTPUT -j "$CHAIN" 2>/dev/null; do :; done
    "$ipt" -w -F "$CHAIN" 2>/dev/null || :
    "$ipt" -w -X "$CHAIN" 2>/dev/null || :
    "$ipt" -w -D INPUT ! -i lo -p tcp --dport "$PORT" -j REJECT 2>/dev/null || :
  done
  iptables -w -D OUTPUT -d 127.0.0.1 -p tcp --dport "$HEALTH_PORT" -m owner ! --uid-owner 0 -j REJECT 2>/dev/null || :
}

app_uid() {
  # Binder package CLI can fail from a detached boot shell; this root-owned
  # PackageManager file provides the user-0 app ID directly.
  uid=$(awk -v p="$PACKAGE" '$1 == p {print $2}' /data/system/packages.list) || return 1
  case "$uid" in '' | *[!0-9]*) return 1 ;; esac
  [ "$uid" -ge 10000 ] && [ "$uid" -lt 20000 ] || return 1
  # Refuse to redirect a shared UID or an absent package.
  row=$(awk -v uid="$uid" '$2 == uid {print $1}' /data/system/packages.list) || return 1
  [ "$row" = "$PACKAGE" ]
}

app_uids() {
  uids=
  for PACKAGE in $PACKAGES; do
    app_uid || return 1
    uids="$uids $uid"
  done
  [ -n "$uids" ]
}

rules_on() {
  family=$1
  shift
  "$family" -w -t nat -N "$CHAIN" && "$family" -w -N "$CHAIN" || return 1
  for network; do
    "$family" -w -t nat -A "$CHAIN" -d "$network" -j RETURN &&
      "$family" -w -A "$CHAIN" -d "$network" -j RETURN || return 1
  done
  for uid in $uids; do
    "$family" -w -t nat -A "$CHAIN" -p tcp -m owner --uid-owner "$uid" -j REDIRECT --to-ports "$PORT" &&
      "$family" -w -A "$CHAIN" -p udp --dport 443 -m owner --uid-owner "$uid" -j REJECT || return 1
  done
  "$family" -w -t nat -A OUTPUT -j "$CHAIN" && "$family" -w -A OUTPUT -j "$CHAIN"
}

[ "${1:-}" = stop ] && {
  touch "$STATE/stop"
  rules_off
  exit 0
}
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
[ -d "$STATE" ] && [ -f "$STATE/config.json" ] && [ ! -e "$STATE/stop" ] || exit 0
[ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] || exit 0

# KernelSU BusyBox supports pathname locks and waits for the supervisor to exit.
[ "${1:-}" = locked ] || exec /data/adb/ksu/bin/busybox flock -n "$STATE/lock" /system/bin/sh "$0" locked "$provider"
rules_off
app_uids || {
  echo "m1-$provider: application UID unavailable or shared"
  exit 1
}
ss -ltn | grep -Eq ":(${PORT}|${HEALTH_PORT})[[:space:]]" && exit 1
iptables -w -I INPUT ! -i lo -p tcp --dport "$PORT" -j REJECT || exit 1
ip6tables -w -I INPUT ! -i lo -p tcp --dport "$PORT" -j REJECT || {
  rules_off
  exit 1
}
trap rules_off EXIT
iptables -w -I OUTPUT -d 127.0.0.1 -p tcp --dport "$HEALTH_PORT" -m owner ! --uid-owner 0 -j REJECT || exit 1
"$MODDIR/sing-box" check -c "$STATE/config.json" || exit 1
"$MODDIR/sing-box" run -c "$STATE/config.json" >"$STATE/sing-box.log" 2>&1 &
pid=$!
trap 'rules_off; kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :' EXIT
trap 'exit 0' INT TERM HUP
attempt=0
while ! ss -ltn | grep -Eq ":${HEALTH_PORT}[[:space:]]"; do
  kill -0 "$pid" 2>/dev/null && [ "$attempt" -lt 20 ] || exit 1
  attempt=$((attempt + 1))
  sleep 1
done
# Probe the same WireGuard outbound before enabling any app redirects.
expected='^ip=.'
[ "$provider" != warp ] || expected='^warp=(on|plus)$'
if ! /system/bin/curl -4 -fsS --max-time 15 --socks5 "127.0.0.1:$HEALTH_PORT" \
  https://www.cloudflare.com/cdn-cgi/trace |
  grep -Eq "$expected"; then
  echo "m1-$provider: tunnel egress probe failed; leaving Android routing untouched"
  exit 1
fi
rules_on iptables 0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16 224.0.0.0/4 || exit 1
rules_on ip6tables ::/128 ::1/128 fc00::/7 fe80::/10 ff00::/8 || exit 1
while kill -0 "$pid" 2>/dev/null && [ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] && [ ! -e "$STATE/stop" ]; do
  previous=$uids
  app_uids && [ "$uids" = "$previous" ] || exit 1
  sleep 5
done
