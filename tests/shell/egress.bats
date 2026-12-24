#!/usr/bin/env bats
# utils/egress.sh

setup() {
  load helpers
  setup_sandbox
  export EGRESS_RUN_DIR="$BATS_TEST_TMPDIR/run" CONF="$BATS_TEST_TMPDIR/conf"
  mkdir -p "$EGRESS_RUN_DIR" "$CONF"
  local name
  for name in proton warp; do
    printf 'DNS = 10.2.0.1\nAllowedIPs = 0.0.0.0/0, ::/0\n' >"$CONF/$name.conf"
  done
  export EGRESS_TUNNELS="proton=$CONF/proton.conf warp=$CONF/warp.conf"

  stub id 'echo 0'
  stub sleep
  stub pgrep 'exit 1'
  # wg-quick keeps NAME.name and a control socket while the tunnel is up.
  stub wg-quick 'name=${2##*/}; name=${name%.conf}
    case "$1" in
    up) [ -z "${WG_UP_FAILS:-}" ] || exit 1
      echo "utun-$name" >"$EGRESS_RUN_DIR/$name.name"; touch "$EGRESS_RUN_DIR/utun-$name.sock" ;;
    down) rm "$EGRESS_RUN_DIR/$name.name" "$EGRESS_RUN_DIR/utun-$name.sock" ;;
    esac'
}

egress() { run bash "$UTILS/egress.sh" "$@"; }

@test "status is off with no tunnel, and needs no root" {
  stub id 'echo 501'
  egress
  [ "$status" -eq 0 ]
  [ "$output" = off ]
}

@test "brings a tunnel up and reports it" {
  egress proton
  [ "$status" -eq 0 ]
  [ "$output" = proton ]
}

@test "takes the old tunnel down before the new one comes up" {
  egress proton
  egress warp
  [ "$output" = warp ]
  run grep '^wg-quick' "$STUB_LOG"
  [ "${lines[1]}" = "wg-quick down $CONF/proton.conf" ]
  [ "${lines[2]}" = "wg-quick up $CONF/warp.conf" ]
}

@test "waits for the old route monitor before the next tunnel" {
  egress proton
  # Still running for the first two looks.
  stub pgrep 'n=$(cat "$EGRESS_RUN_DIR/n" 2>/dev/null || echo 0); echo $((n + 1)) >"$EGRESS_RUN_DIR/n"; [ "$n" -lt 2 ]'
  egress warp
  [ "$output" = warp ]
  run grep -c '^sleep' "$STUB_LOG"
  [ "$output" = 2 ]
}

@test "stops instead of saving the wrong DNS when the monitor never exits" {
  egress proton
  stub pgrep
  egress warp
  [ "$status" -eq 1 ]
  assert_output_contains "DNS servers were not put back"
  run grep -c "up $CONF/warp.conf" "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "off takes the active tunnel down" {
  egress proton
  egress off
  [ "$status" -eq 0 ]
  [ "$output" = off ]
}

@test "asking for the active tunnel changes nothing" {
  egress proton
  egress proton
  run grep -c '^wg-quick' "$STUB_LOG"
  [ "$output" = 1 ]
}

@test "a name file left by a killed wireguard-go does not count as up" {
  echo utun9 >"$EGRESS_RUN_DIR/proton.name"
  egress
  [ "$output" = off ]
}

@test "refuses a profile that would leak, and leaves the active tunnel up" {
  egress warp
  echo 'AllowedIPs = 0.0.0.0/0' >"$CONF/proton.conf"
  egress proton
  [ "$status" -eq 1 ]
  assert_output_contains "does not route ::/0"
  printf 'AllowedIPs = 0.0.0.0/0, ::/0\n' >"$CONF/proton.conf"
  egress proton
  [ "$status" -eq 1 ]
  assert_output_contains "has no DNS line"
  egress
  [ "$output" = warp ]
}

@test "rejects a tunnel this host does not declare" {
  egress mullvad
  [ "$status" -eq 1 ]
  assert_output_contains "no tunnel named mullvad"
}

@test "says so when the new tunnel fails" {
  egress proton
  WG_UP_FAILS=1 egress warp
  [ "$status" -eq 1 ]
  assert_output_contains "egress is off"
}
