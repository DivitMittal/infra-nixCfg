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

case ${1:-boot} in
stop)
  touch "$STATE/stop"
  stop_core
  exit 0
  ;;
boot) ;;
*) exit 2 ;;
esac

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
[ -d "$STATE" ] && [ ! -e "$STATE/stop" ] || exit 0

# Providers with apps (from Nix) and a provisioned private endpoint.
selected=
for provider in @providers@; do
  [ -f "$STATE/$provider.json" ] && selected="$selected${selected:++}$provider"
done
[ -n "$selected" ] || exit 0
config=$MODDIR/config/$selected.json
set -- -c "$config"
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
