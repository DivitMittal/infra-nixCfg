#!/system/bin/sh
# Starts sing-box with the Nix-generated config for the provisioned providers.
# sing-box owns the per-package TUN, routing rules and cleanup. This script
# only chooses the config and restarts the core if it exits.
MODDIR=${0%/*}
STATE=/data/adb/m1-exit
umask 077

stop_core() {
  [ -f "$STATE/pid" ] && kill "$(cat "$STATE/pid")" 2>/dev/null
  rm -f "$STATE/pid"
}

loop_alive() {
  [ -f "$STATE/loop.pid" ] && kill -0 "$(cat "$STATE/loop.pid")" 2>/dev/null
}

case ${1:-boot} in
stop)
  touch "$STATE/stop"
  stop_core
  exit 0
  ;;
restart)
  # A running loop restarts the core itself; otherwise start a fresh loop.
  rm -f "$STATE/stop"
  if loop_alive; then
    stop_core
  else
    nohup sh "$MODDIR/service.sh" boot >/dev/null 2>&1 &
  fi
  exit 0
  ;;
boot) ;;
*) exit 2 ;;
esac

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
[ -d "$STATE" ] && [ ! -e "$STATE/stop" ] || exit 0
loop_alive && exit 0
echo $$ >"$STATE/loop.pid"

# Providers with apps (from Nix) and a provisioned private endpoint.
selected=
for provider in @providers@; do
  [ -f "$STATE/$provider.json" ] && selected="$selected${selected:++}$provider"
done
[ -n "$selected" ] || exit 0

# Clash API secret for the dashboard. Generated on the device, root-only.
if [ ! -s "$STATE/api.json" ]; then
  secret=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')
  printf '{"experimental":{"clash_api":{"secret":"%s"}}}\n' "$secret" >"$STATE/api.json"
fi

config=$MODDIR/config/$selected.json
set -- -c "$config" -c "$STATE/api.json"
for provider in $(echo "$selected" | tr + ' '); do
  set -- "$@" -c "$STATE/$provider.json"
done
"$MODDIR/sing-box" check "$@" >"$STATE/check.log" 2>&1 || exit 1

while [ ! -e "$STATE/stop" ] && [ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ]; do
  "$MODDIR/sing-box" run "$@" >>"$STATE/sing-box.log" 2>&1 &
  echo $! >"$STATE/pid"
  wait $!
  rm -f "$STATE/pid"
  sleep 5
done
