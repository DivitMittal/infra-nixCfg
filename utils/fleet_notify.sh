#!/usr/bin/env bash
# Send what changed among Prometheus' firing alerts to one ntfy topic, and keep
# a dead man's switch there. Run it every minute (hosts/nixos/MON1/status.nix).
#
# Prometheus does the judging: thresholds and "for how long" are its alert
# rules. This only compares the firing list with the last one it delivered, so
# a failed send is retried by the next run.
#
# The switch is a message ntfy holds for 35 minutes and that every beat pushes
# back (https://docs.ntfy.sh/publish/#updating-scheduled-notifications). If MON1,
# its Prometheus or the house's internet stops, the beats stop and ntfy delivers
# it. A beat every 15 minutes is 96 of the 250 messages a day ntfy.sh allows.
set -euo pipefail

prometheus="${FLEET_PROMETHEUS:-http://localhost:9090}"
state="${STATE_DIRECTORY:?}"
# Holds the topic's full URL. The URL is the password on a public server, so it
# goes to curl on stdin, never in its arguments.
url_file="${NTFY_URL_FILE:?}"
beat_every=$((15 * 60))
silent_after=$((35 * 60))

publish() {
  local path="$1" message="$2" url header
  shift 2
  url=$(<"$url_file")
  {
    printf 'url = "%s%s"\n' "${url%/}" "$path"
    for header in "$@"; do printf 'header = "%s"\n' "$header"; done
  } | curl -fsS --max-time 15 -o /dev/null -K - --data-binary "$message"
}

touch "$state/firing"
curl -fsS --max-time 10 "$prometheus/api/v1/alerts" |
  jq -er '.data.alerts | map(select(.state == "firing") | .annotations.summary) | unique | join("\n")' |
  sed '/^$/d' | LC_ALL=C sort -u >"$state/firing.new"

started=$(LC_ALL=C comm -13 "$state/firing" "$state/firing.new")
ended=$(LC_ALL=C comm -23 "$state/firing" "$state/firing.new")
if [[ -n $started ]]; then
  publish "" "$started${ended:+$'\n\nResolved:\n'$ended}" "Title: MON1: $(wc -l <"$state/firing.new") firing" "Priority: high" "Tags: rotating_light"
elif [[ -n $ended ]]; then
  publish "" $'Resolved:\n'"$ended" "Title: MON1: resolved" "Tags: white_check_mark"
fi
mv "$state/firing.new" "$state/firing"

now=$(date +%s)
last=$(cat "$state/beat" 2>/dev/null || echo 0)
if ((now - last >= beat_every)); then
  publish /mon1-beat "MON1 has not reported for 35 minutes. It, its Prometheus or the house's internet is down." \
    "In: 35m" "Title: MON1 is silent" "Priority: high" "Tags: skull"
  if ((last > 0 && now - last >= silent_after)); then
    publish "" "Reporting again after $(((now - last) / 60)) minutes." "Title: MON1 is back" "Tags: white_check_mark"
  fi
  echo "$now" >"$state/beat"
fi
