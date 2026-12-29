#!/usr/bin/env bash
# Every check on MON1, from the `check:up` series that hosts/nixos/MON1/status.nix
# records. One query step and two renderers, joined by JSON:
#
#   fleet-status              table for people
#   fleet-status json         the same data for programs
#   fleet-status text|html -  render that JSON from stdin
#
# Exit status: 0 all up, 1 something is down, 2 no answer from Prometheus.
set -euo pipefail

prometheus="${FLEET_PROMETHEUS:-http://mon1.lab.qezta.com:9090}"

api() {
  local path="$1" arg
  shift
  local args=()
  for arg in "$@"; do args+=(--data-urlencode "$arg"); done
  curl -fsS --max-time 10 -G "$prometheus/api/v1/$path" "${args[@]}"
}

collect() {
  local now
  now=$(date +%s)
  {
    api query "time=$now" 'query=check:up' &&
      api query "time=$now" 'query=avg_over_time(check:up[1d])' &&
      api query "time=$now" 'query=avg_over_time(check:up[30d])' &&
      # 48 half-hour averages, oldest first.
      api query_range "start=$((now - 47 * 1800))" "end=$now" step=1800 \
        'query=avg_over_time(check:up[30m])'
  } | jq -es --argjson now "$now" '
    def by_check(f): map({key: .metric.check, value: f}) | from_entries;
    map(.data.result) as [$up, $day, $month, $history]
    | ($day | by_check(.value[1] | tonumber)) as $day
    | ($month | by_check(.value[1] | tonumber)) as $month
    | ($history | by_check(.values | map({key: (.[0] | tostring), value: (.[1] | tonumber)}) | from_entries)) as $history
    | [range(47; -1; -1) | $now - . * 1800 | tostring] as $slots
    | {
        generated: $now,
        checks: ($up | map(.metric.check as $name | {
          name: $name,
          kind: .metric.kind,
          up: (.value[1] == "1"),
          day: $day[$name],
          month: $month[$name],
          history: ($history[$name] // {} | [.[$slots[]]])
        }) | sort_by(.kind, .name))
      }
    # No series at all means the rules never ran, not that all is well.
    | if .checks == [] then empty else . end'
}

# Shared by both renderers. Percentages round down, so 100% means no failure.
# shellcheck disable=SC2016 # jq variables
defs='
  def titles: {node: "hosts", ping: "network", http: "services"};
  def pct: if . == null then "-" else (. * 1000 | floor / 10 | tostring) + "%" end;
  def verdict: map(select(.up | not) | .name) | if . == [] then "all up" else "down: " + join(", ") end;
  def groups: group_by(.kind) | sort_by(.[0].kind | {node: 0, ping: 1, http: 2}[.]);
  def stamp: .generated | strflocaltime("%Y-%m-%d %H:%M %Z");
'

render_text() {
  jq -r "$defs"'
    def pad($n): . + " " * ([$n - length, 0] | max);
    def lpad($n): " " * ([$n - length, 0] | max) + .;
    def bar: map(if . == null then "·" elif . == 1 then "█" elif . > 0 then "▄" else "_" end) | join("");
    "\(.checks | verdict)   \(stamp)",
    (.checks | groups[] |
      "",
      ((.[0].kind | titles[.]) | pad(24)) + "      " + ("24h" | lpad(6)) + ("30d" | lpad(8)),
      (.[] | "  " + (.name | pad(22)) + (if .up then "up    " else "DOWN  " end)
        + (.day | pct | lpad(6)) + (.month | pct | lpad(8)) + "  " + (.history | bar)))'
}

render_html() {
  jq -r "$defs"'
    def tick: "<i class=" + (if . == null then "n" elif . == 1 then "u" elif . > 0 then "p" else "d" end) + "></i>";
    "<!doctype html>
<html lang=en>
<meta charset=utf-8>
<meta name=viewport content=\"width=device-width\">
<meta http-equiv=refresh content=60>
<title>\(.checks | verdict | @html)</title>
<style>
body{background:#060606;color:#ccc;font:14px/1.7 ui-monospace,monospace;max-width:46rem;margin:3rem auto;padding:0 1rem}
h1,h2,th{font-size:1em;font-weight:400}h1{margin:0}h2{margin:0}
p,th,.up{color:#777}p{margin:0 0 2rem}.down,.down a{color:#ff0052}
table{width:100%;table-layout:fixed;border-collapse:collapse;margin-bottom:2rem}
td,th{padding:.1rem 0;width:4rem;text-align:right}td:first-child,th:first-child{width:auto;text-align:left}
td:last-child,th:last-child{width:15rem;padding-left:1rem}
.bar{display:flex;gap:2px;height:1em}i{flex:1;background:#555}
.p{background:#ff005280}.d{background:#ff0052}.n{background:#1a1a1a}
@media(max-width:36rem){td:last-child,th:last-child{display:none}}
</style>
<h1 class=\(if all(.checks[]; .up) then "up" else "down" end)>\(.checks | verdict | @html)</h1>
<p>\(stamp) · <a href=status.txt style=color:inherit>text</a> · <a href=status.json style=color:inherit>json</a></p>",
    (.checks | groups[] |
      "<table><tr><th><h2>\(.[0].kind | titles[.])</h2><th><th>24h<th>30d<th>",
      (.[] | "<tr class=\(if .up then "ok" else "down" end)><td>\(.name | @html)<td>\(if .up then "up" else "down" end)<td>\(.day | pct)<td>\(.month | pct)<td><div class=bar role=img aria-label=\"last 24 hours\">\(.history | map(tick) | add)</div>"),
      "</table>")'
}

main() {
  local format="${1:-text}" source="${2:-}" data
  case "$format" in
  text | json | html) ;;
  *)
    echo "usage: fleet-status [text|json|html] [-]" >&2
    exit 64
    ;;
  esac

  if [[ $source == - ]]; then
    data=$(cat)
  else
    data=$(collect) || {
      echo "fleet-status: no checks from $prometheus" >&2
      exit 2
    }
  fi

  case "$format" in
  json) printf '%s\n' "$data" ;;
  text) render_text <<<"$data" ;;
  html) render_html <<<"$data" ;;
  esac
  jq -e 'all(.checks[]; .up)' <<<"$data" >/dev/null
}

main "$@"
