#!/usr/bin/env bash
# Switch this Mac's egress between wg-quick tunnels, one at a time. Installed as
# `egress` by modules/hosts/darwin/egress.nix, which sets EGRESS_TUNNELS to
# "name=/path/name.conf" words. The tailnet stays up throughout: wg-quick adds
# 0.0.0.0/1 + 128.0.0.0/1, and tailscaled's utun routes are more specific.
set -euo pipefail

run=${EGRESS_RUN_DIR:-/var/run/wireguard}
tunnels=${EGRESS_TUNNELS:-}

die() {
  printf 'egress: %s\n' "$1" >&2
  exit 1
}

names() {
  local t
  for t in $tunnels; do printf '%s ' "${t%%=*}"; done
}

conf_of() {
  local t
  for t in $tunnels; do
    if [ "${t%%=*}" = "$1" ]; then
      printf '%s\n' "${t#*=}"
      return
    fi
  done
  die "no tunnel named $1 on this host. Declared: $(names)"
}

# wireguard-go writes the utun name to a root-only file and leaves it behind if it
# is killed, so check the control socket too when the file is readable.
is_up() {
  local file=$run/$1.name
  [ -e "$file" ] || return 1
  [ ! -r "$file" ] || [ -e "$run/$(cat "$file").sock" ]
}

down() {
  local conf tries=50
  conf=$(conf_of "$1")
  wg-quick down "$conf"
  # wg-quick's route monitor puts the old DNS servers back after `down` has
  # returned. A second tunnel started before that would record this tunnel's
  # DNS as the original and leave it behind.
  while pgrep -f "wg-quick[^ ]* up $conf\$" >/dev/null; do
    tries=$((tries - 1))
    [ "$tries" -gt 0 ] || die "$1 is down, but its DNS servers were not put back"
    sleep 0.2
  done
}

down_all() {
  local name
  for name in $(names); do
    if is_up "$name"; then down "$name"; fi
  done
}

status() {
  local name
  for name in $(names); do
    if is_up "$name"; then
      printf '%s\n' "$name"
      return
    fi
  done
  echo off
}

want=${1:-status}
case "$want" in
status)
  status
  exit
  ;;
-h | --help)
  printf 'usage: egress [status|off|NAME]\nNAME: %s\n' "$(names)"
  exit
  ;;
off) ;;
*) conf=$(conf_of "$want") ;;
esac

[ "$(id -u)" = 0 ] || exec sudo -- "$0" "$@"

if [ "$want" != off ]; then
  if is_up "$want"; then
    printf '%s\n' "$want"
    exit
  fi
  # Check before the current tunnel goes down.
  [ -f "$conf" ] || die "$conf does not exist"
  grep -Eq '^AllowedIPs *=.*::/0' "$conf" || die "$conf does not route ::/0, so IPv6 would bypass it"
  grep -Eq '^DNS *=' "$conf" || die "$conf has no DNS line, so lookups would bypass it"
fi

down_all
if [ "$want" != off ]; then
  wg-quick up "$conf" || die "$want did not come up; egress is off"
fi
status
