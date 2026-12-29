#!/usr/bin/env bash

# @raycast.title Largest CPU Process
# @raycast.author Caleb Stauffer
# @raycast.authorURL https://github.com/crstauf
# @raycast.description Report process with largest system CPU usage.

# @raycast.icon 📈
# @raycast.mode inline
# @raycast.packageName System
# @raycast.refreshTime 3m
# @raycast.schemaVersion 1

set -euo pipefail

ps -exco pcpu,comm | awk '
  BEGIN { max = -1 }
  NR > 1 && $1 + 0 > max {
    max = $1 + 0
    pct = $1
    sub(/^[[:space:]]*[^[:space:]]+[[:space:]]+/, "")
    cmd = $0
  }
  END {
    if (max >= 0) printf "%s - %s%%\n", cmd, pct
  }
'
