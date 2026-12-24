#!/usr/bin/env bats
# utils/egress.sh

setup() {
  load helpers
  setup_sandbox
  export EGRESS_RUN_DIR="$BATS_TEST_TMPDIR/run" EGRESS_DB_DIR="$BATS_TEST_TMPDIR/db"
  export EGRESS_CONFIG="$BATS_TEST_TMPDIR/fragments" EGRESS_JOB=org.nixos.egress EGRESS_TUN=utun90
  export EGRESS_TUNNELS="proton=/p.conf warp=/w.conf:/w.key" EGRESS_ROUTED=
  export UP="$BATS_TEST_TMPDIR/up" DNS="$BATS_TEST_TMPDIR/dns"
  mkdir -p "$EGRESS_CONFIG" "$DNS"
  local f
  for f in base mode-proton mode-warp provider-proton provider-warp route-1-sites-direct route-1-sites-warp; do
    echo '{}' >"$EGRESS_CONFIG/$f.json"
  done
  echo 192.168.2.1 >"$DNS/Wi-Fi"
  : >"$DNS/Thunderbolt Bridge"

  stub id 'echo 0'
  stub sleep
  stub sing-box '[ -z "${CHECK_FAILS:-}" ]'
  stub egress-endpoint 'echo "{\"key\": \"$*\"}"'
  # The interface is there while the launchd job runs.
  stub ifconfig '[ -e "$UP" ]'
  stub launchctl 'case "$1" in
    kill) rm -f "$UP" ;;
    kickstart) [ -n "${START_FAILS:-}" ] || touch "$UP" ;;
    esac'
  stub networksetup 'case "$1" in
    -listallnetworkservices) printf "%s\n" "An asterisk (*) denotes a disabled service." Wi-Fi "*Thunderbolt Bridge" ;;
    -getdnsservers) if [ -s "$DNS/$2" ]; then cat "$DNS/$2"; else echo "There are no DNS Servers set on $2."; fi ;;
    -setdnsservers) s=$2; shift 2; printf "%s\n" "$@" >"$DNS/$s" ;;
    esac'
}

egress() { run bash "$UTILS/egress.sh" "$@"; }
dns() { paste -sd ' ' "$DNS/$1"; }

@test "status is off with no tunnel, and needs no root" {
  stub id 'echo 501'
  egress
  [ "$status" -eq 0 ]
  [ "$output" = off ]
}

@test "starts sing-box with the chosen exit and the direct rules only" {
  egress proton
  [ "$status" -eq 0 ]
  [ "$output" = proton ]
  run ls "$EGRESS_RUN_DIR/config"
  [ "$(paste -sd ' ' <<<"$output")" = "base.json endpoint-proton.json mode-proton.json provider-proton.json route-1-sites-direct.json" ]
}

@test "loads another provider's endpoint when something is pinned to it" {
  EGRESS_ROUTED="mullvad warp" egress proton
  run ls "$EGRESS_RUN_DIR/config"
  assert_output_contains endpoint-warp.json
  assert_output_contains route-1-sites-warp.json
  [[ "$output" != *mode-warp* && "$output" != *mullvad* ]]
  grep -q 'warp /w.conf /w.key' "$EGRESS_RUN_DIR/config/endpoint-warp.json"
}

@test "keeps the keys private and the choice readable" {
  egress proton
  [ "$(stat -c %a "$EGRESS_RUN_DIR/config")" = 700 ]
  [ "$(stat -c %a "$EGRESS_RUN_DIR/config/endpoint-proton.json")" = 600 ]
  [ "$(stat -c %a "$EGRESS_RUN_DIR/choice")" = 644 ]
}

@test "replaces every service's DNS servers, and off puts them back" {
  egress proton
  [ "$(dns Wi-Fi)" = "1.1.1.1 2606:4700:4700::1111" ]
  [ "$(dns "Thunderbolt Bridge")" = "1.1.1.1 2606:4700:4700::1111" ]
  # A second switch must not take our own servers for the original ones.
  egress warp
  [ "$output" = warp ]
  egress off
  [ "$output" = off ]
  [ "$(dns Wi-Fi)" = 192.168.2.1 ]
  [ "$(dns "Thunderbolt Bridge")" = Empty ]
  [ ! -e "$EGRESS_RUN_DIR/config" ]
}

@test "puts back several DNS servers as separate arguments" {
  printf '10.0.0.1\n10.0.0.2\n' >"$DNS/Wi-Fi"
  egress proton
  egress off
  [ "$(wc -l <"$DNS/Wi-Fi")" -eq 2 ]
}

@test "a rejected config leaves the current tunnel alone" {
  egress proton
  CHECK_FAILS=1 egress warp
  [ "$status" -eq 1 ]
  assert_output_contains "nothing changed"
  egress
  [ "$output" = proton ]
  [ -z "$(find "$EGRESS_RUN_DIR" -name 'new.*')" ]
}

@test "an unreadable profile leaves the current tunnel alone" {
  egress proton
  stub egress-endpoint 'exit 1'
  egress warp
  [ "$status" -eq 1 ]
  egress
  [ "$output" = proton ]
}

@test "says so when sing-box does not start" {
  START_FAILS=1 egress proton
  [ "$status" -eq 1 ]
  assert_output_contains "sing-box did not start"
  [ "$(dns Wi-Fi)" = 192.168.2.1 ]
}

@test "status fails while the chosen tunnel is down" {
  egress proton
  rm "$UP"
  egress
  [ "$status" -eq 1 ]
  assert_output_contains "not tunneled"
}

@test "the job puts back DNS servers left by a power cut" {
  egress proton
  rm -r "$EGRESS_RUN_DIR" "$UP"
  egress run
  [ "$status" -eq 0 ]
  [ "$(dns Wi-Fi)" = 192.168.2.1 ]
}

@test "the job runs sing-box on the chosen config" {
  egress proton
  egress run
  grep -qx "sing-box run -C $EGRESS_RUN_DIR/config" "$STUB_LOG"
}

@test "rejects a tunnel this host does not declare" {
  egress mullvad
  [ "$status" -eq 1 ]
  assert_output_contains "no tunnel named mullvad"
}
