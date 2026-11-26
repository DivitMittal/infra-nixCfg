#!/usr/bin/env bash
# Linux, Bash 4+, jq, awk, and GNU coreutils. Pass the generated ExecStart
# shell script, not monitoring.nix or the systemd unit. Do not run as root.
# Usage: bash tests/shell/mon1-board-smoke.sh /path/to/unit-script-mon1-status-start
set -euo pipefail
export LC_ALL=C

if [[ $# != 1 || ! -f $1 || ! -r $1 ]]; then
  printf 'Usage: %s GENERATED_MON1_BOARD_SCRIPT\n' "$0" >&2
  exit 2
fi
if (( EUID == 0 )); then
  printf 'Run the board smoke test as an unprivileged user.\n' >&2
  exit 2
fi
for tool in jq awk timeout; do
  command -v "$tool" >/dev/null || { printf 'Missing tool: %s\n' "$tool" >&2; exit 2; }
done

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
mkdir "$scratch/bin"

# PATH stubs alone cannot intercept shell redirections. Redirect the board's
# literal device, sysfs, and runtime paths in a disposable copy before running.
# Leave the original artifact untouched, including when it is in /nix/store.
board=$(<"$1")
board=${board//\/dev\/tty1/\$MON1_SMOKE_DIR\/tty1}
board=${board//\/sys\/class\/graphics\/fb0\/blank/\$MON1_SMOKE_DIR\/fb-blank}
board=${board//\/run\/mon1-status/\$MON1_SMOKE_DIR\/runtime}
printf '%s\n' "$board" > "$scratch/board.sh"

cat > "$scratch/bin/fake-tool" <<'STUB'
#!/usr/bin/env bash
set -eu
case ${0##*/} in
  stty|chvt|setterm) exit 0 ;;
  curl) ;;
  *) exit 90 ;;
esac

url= query= output=
while (($#)); do
  case $1 in
    http://*) url=$1; shift ;;
    --data-urlencode) query=${2#query=}; shift 2 ;;
    -o|--output) output=$2; shift 2 ;;
    --max-time) shift 2 ;;
    -fsS|-G) shift ;;
    *) printf 'Unexpected curl argument: %s\n' "$1" >&2; exit 91 ;;
  esac
done
case $url in
  */-/ready)
    echo ready >> "$MON1_SMOKE_DIR/requests"
    [[ $MON1_SMOKE_CASE != down ]]
    exit ;;
  */api/v1/query) ;;
  *) printf 'Unexpected curl URL: %s\n' "$url" >&2; exit 92 ;;
esac

nodes=(192.168.2.3:9100 T2.lan:9100 T3.lan:9100 localhost:9100)
case $query in
  'up{job="node"}') metric=up; value=1; targets=("${nodes[@]}") ;;
  *node_cpu_seconds_total*) metric=cpu; value=12; targets=("${nodes[@]}") ;;
  *node_memory_MemAvailable_bytes*) metric=mem; value=34; targets=("${nodes[@]}") ;;
  *node_filesystem_avail_bytes*) metric=disk; value=56; targets=("${nodes[@]}") ;;
  probe_success|probe_success\{*)
    metric=probe; value=1
    targets=(192.168.2.1 192.168.2.2 1.1.1.1 8.8.8.8 http://192.168.2.1 http://192.168.2.2 http://T3.lan:31200) ;;
  *) printf 'Unexpected Prometheus query: %s\n' "$query" >&2; exit 93 ;;
esac
printf '%s\n' "$metric" >> "$MON1_SMOKE_DIR/requests"
{
  printf '{"status":"success","data":{"resultType":"vector","result":['
  comma=
  for target in "${targets[@]}"; do
    sample=$value
    if [[ $MON1_SMOKE_CASE == failures && $metric:$target == @(up:T2.lan:9100|probe:http://T3.lan:31200) ]]; then
      sample=0
    fi
    if [[ $MON1_SMOKE_CASE == waiting ]]; then
      [[ $metric:$target != up:T2.lan:9100 ]] || continue
      [[ $metric:$target != cpu:T2.lan:9100 ]] || sample=NaN
    fi
    printf '%s{"metric":{"instance":"%s"},"value":[0,"%s"]}' "$comma" "$target" "$sample"
    comma=,
  done
  printf ']}}\n'
} > "${output:-/dev/stdout}"
STUB
chmod +x "$scratch/bin/fake-tool"
for tool in curl chvt stty setterm; do
  ln -s fake-tool "$scratch/bin/$tool"
done

fail() {
  printf 'FAIL (%s): %s\n' "$scenario" "$*" >&2
  cat "$case_dir/plain" "$case_dir/stderr" >&2
  exit 1
}
expect() { grep -Eq "$1" "$case_dir/plain" || fail "missing pattern: $1"; }
reject() { if grep -Eq "$1" "$case_dir/plain"; then fail "unexpected pattern: $1"; fi; }

for scenario in clear failures waiting down; do
  case_dir=$scratch/$scenario
  mkdir -p "$case_dir/runtime"
  touch "$case_dir/tty1" "$case_dir/fb-blank" "$case_dir/requests" "$case_dir/plain"
  # Source in a child Bash and exit at the first inter-frame sleep. A timeout
  # makes a loop regression fail instead of hanging the test.
  if ! PATH="$scratch/bin:$PATH" MON1_SMOKE_DIR="$case_dir" MON1_SMOKE_CASE="$scenario" \
    timeout 15s "$BASH" -e -c '
      sleep() { printf "frame complete\n" > "$MON1_SMOKE_DIR/frame"; exit 0; }
      source "$1"
    ' smoke-board "$scratch/board.sh" </dev/null >"$case_dir/raw" 2>"$case_dir/stderr"; then
    fail 'board execution failed or timed out'
  fi
  sed -E $'s/\033\\[[0-?]*[ -/]*[@-~]//g' "$case_dir/raw" > "$case_dir/plain"
  [[ -s $case_dir/frame ]] || fail 'board exited before completing a frame'
  case $scenario in
    clear)
      expect '^ALL CLEAR[[:space:]]+MON1$'
      expect '^  T2 +UP +cpu +12% +mem +34% +disk +56%'
      expect '^  RSSHub +http://T3\.lan:31200 +OK'
      reject '(DOWN|FAIL|WAIT)'
      ;;
    failures)
      expect '^ *2 DOWN +MON1$'
      expect '^  T2 +DOWN +cpu'
      expect '^  RSSHub +http://T3\.lan:31200 +FAIL'
      expect '^  T1 +UP +cpu'
      reject 'ALL CLEAR'
      ;;
    waiting)
      expect '^WAITING +MON1$'
      expect '^  T2 +WAIT +cpu +- +mem +34% +disk +56%'
      reject 'ALL CLEAR'
      ;;
    down)
      expect '^ *PROMETHEUS DOWN'
      reject '^(ALL CLEAR|NODES|PROBES)'
      ;;
  esac
  expected_requests=$'ready\nup\ncpu\nmem\ndisk\nprobe'
  [[ $scenario != down ]] || expected_requests=ready
  [[ $(<"$case_dir/requests") == "$expected_requests" ]] || fail 'unexpected Prometheus request sequence'
  printf 'PASS: %s\n' "$scenario"
done
