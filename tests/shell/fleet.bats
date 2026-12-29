#!/usr/bin/env bats
# utils/fleet_{status,notify,screen}.sh, against a canned Prometheus.

setup() {
  load helpers
  REAL_TOOLS+=(comm date jq sed sort stat touch wc)
  setup_sandbox
  export FLEET_PROMETHEUS=http://prom
  export RESPONSES="$BATS_TEST_TMPDIR/responses"
  mkdir -p "$RESPONSES"
}

# curl for fleet-status: answers by the PromQL it is asked.
stub_prometheus() {
  stub curl 'case "$*" in
    *"avg_over_time(check:up[1d])"*) cat "$RESPONSES/day" ;;
    *"avg_over_time(check:up[30d])"*) cat "$RESPONSES/month" ;;
    *query_range*) cat "$RESPONSES/history" ;;
    *"query=check:up"*) cat "$RESPONSES/up" ;;
    *) exit 22 ;;
  esac'
  series up "$1" 1
  series day 0.99996 1
  series month 0.5 1
  echo '{"data":{"result":[]}}' >"$RESPONSES/history"
}

# series <file> <value of T1> <value of router>
series() {
  printf '{"data":{"result":[
    {"metric":{"check":"T1","kind":"node"},"value":[0,"%s"]},
    {"metric":{"check":"router","kind":"ping"},"value":[0,"%s"]}]}}\n' "$2" "$3" >"$RESPONSES/$1"
}

status() {
  run bash "$UTILS/fleet_status.sh" "$@"
}

@test "fleet-status exits 0 and says so when everything is up" {
  stub_prometheus 1
  status
  [ "$status" -eq 0 ]
  assert_output_contains "all up"
}

@test "fleet-status exits 1 and names what is down" {
  stub_prometheus 0
  status
  [ "$status" -eq 1 ]
  assert_output_contains "down: T1"
}

@test "fleet-status never rounds a failure up to 100%" {
  stub_prometheus 1
  status
  assert_output_contains "99.9%"
}

@test "fleet-status exits 2 when Prometheus does not answer" {
  stub curl 'exit 7'
  status
  [ "$status" -eq 2 ]
}

@test "fleet-status treats no series as an error, not as all up" {
  stub_prometheus 1
  echo '{"data":{"result":[]}}' >"$RESPONSES/up"
  status
  [ "$status" -eq 2 ]
}

@test "fleet-status renders its own JSON from stdin and escapes names" {
  stub curl 'exit 7'
  run bash "$UTILS/fleet_status.sh" html - <<<'{"generated":0,"checks":[{"name":"<b>","kind":"http","up":true,"day":1,"month":null,"history":[null,1,0.5,0]}]}'
  [ "$status" -eq 0 ]
  assert_output_contains "&lt;b&gt;"
  assert_output_contains "<i class=n></i><i class=u></i><i class=p></i><i class=d></i>"
}

# curl for fleet-notify: alerts from a file; publishes log what came on stdin.
stub_notify() {
  export STATE_DIRECTORY="$BATS_TEST_TMPDIR/state"
  export NTFY_URL_FILE="$BATS_TEST_TMPDIR/url"
  export SENT="$BATS_TEST_TMPDIR/sent"
  mkdir -p "$STATE_DIRECTORY"
  echo https://ntfy.example/secret-topic >"$NTFY_URL_FILE"
  : >"$SENT"
  stub curl 'case "$*" in
    *api/v1/alerts*) cat "$RESPONSES/alerts" ;;
    *) [ -z "${NTFY_DOWN:-}" ] || exit 22; { cat; echo "body: ${*: -1}"; } >>"$SENT" ;;
  esac'
  firing "$@"
}

firing() {
  jq -n '[($ARGS.positional[] | {state: "firing", annotations: {summary: .}}),
    {state: "pending", annotations: {summary: "pending one"}}] | {data: {alerts: .}}' --args "$@" >"$RESPONSES/alerts"
}

refute_sent() {
  if grep -q "$1" "$SENT"; then return 1; fi
}

notify() {
  : >"$SENT"
  run bash "$UTILS/fleet_notify.sh"
}

@test "fleet-notify sends a new alert once, then its resolution" {
  stub_notify "T3 is down"
  notify
  [ "$status" -eq 0 ]
  grep -q "body: T3 is down" "$SENT"
  refute_sent "pending one"
  notify
  [ ! -s "$SENT" ]
  firing
  notify
  grep -q "MON1: resolved" "$SENT"
}

@test "fleet-notify retries an alert that ntfy did not take" {
  stub_notify "T3 is down"
  NTFY_DOWN=1 notify
  [ "$status" -ne 0 ]
  notify
  [ "$status" -eq 0 ]
  grep -q "body: T3 is down" "$SENT"
}

@test "fleet-notify pushes the dead man's switch back every 15 minutes" {
  stub_notify
  notify
  grep -q "secret-topic/mon1-beat" "$SENT"
  grep -q "In: 35m" "$SENT"
  notify
  [ ! -s "$SENT" ]
  echo $(($(date +%s) - 901)) >"$STATE_DIRECTORY/beat"
  notify
  grep -q "mon1-beat" "$SENT"
  refute_sent "MON1 is back"
}

@test "fleet-notify reports the return after a silence, and stops beating without Prometheus" {
  stub_notify
  echo $(($(date +%s) - 3000)) >"$STATE_DIRECTORY/beat"
  : >"$RESPONSES/alerts"
  notify
  [ "$status" -ne 0 ]
  [ ! -s "$SENT" ]
  firing
  notify
  grep -q "MON1 is back" "$SENT"
}

@test "fleet-notify keeps the topic out of curl's arguments" {
  stub_notify "T3 is down"
  notify
  refute_logged "secret-topic"
}

# Draws the page of stub_prometheus and drops the colours and cursor codes.
screen() {
  run bash "$UTILS/fleet_screen.sh" "$PAGE"
  plain=$(sed -E $'s/\e(\\[[?0-9]*[A-Za-z]|\\]P.{7})//g' <<<"$output")
}

@test "fleet-screen shows the page as it is when everything is up" {
  PAGE="$BATS_TEST_TMPDIR/status.txt"
  stub_prometheus 1
  bash "$UTILS/fleet_status.sh" >"$PAGE"
  screen
  [ "$status" -eq 0 ]
  [[ $plain == "$(cat "$PAGE")"*"log in: Alt+F2"* ]]
  [[ $output != *$'\e[31m'* ]]
}

@test "fleet-screen marks what is down in red" {
  PAGE="$BATS_TEST_TMPDIR/status.txt"
  stub_prometheus 0
  bash "$UTILS/fleet_status.sh" >"$PAGE" || true
  screen
  [[ $output == *$'\e[31mdown: T1'* ]]
  [[ $output == *$'\e[31m  T1 '* ]]
  [[ $output != *$'\e[31m  router'* ]]
}

@test "fleet-screen says when the page is old or missing" {
  PAGE="$BATS_TEST_TMPDIR/status.txt"
  screen
  [ "$status" -eq 0 ]
  assert_output_contains "no status page yet"
  echo "all up" >"$PAGE"
  touch -d "@$(($(date +%s) - 600))" "$PAGE"
  screen
  assert_output_contains "NOT UPDATED for 10 min"
  assert_output_contains "all up"
}
