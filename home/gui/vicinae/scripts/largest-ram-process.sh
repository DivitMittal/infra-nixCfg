#!/usr/bin/env bash

# @raycast.title Largest RAM Process
# @raycast.author Caleb Stauffer
# @raycast.authorURL https://github.com/crstauf
# @raycast.description Report process with largest system RAM usage.

# @raycast.icon 📈
# @raycast.mode inline
# @raycast.packageName System
# @raycast.refreshTime 3m
# @raycast.schemaVersion 1

set -euo pipefail

ps -exco rss,comm | awk '
  BEGIN { max = -1 }
  NR > 1 && $1 + 0 > max {
    max = $1 + 0
    kb = $1 + 0
    sub(/^[[:space:]]*[^[:space:]]+[[:space:]]+/, "")
    cmd = $0
  }
  END {
    if (max < 0) exit
    if (kb < 1024) printf "%s - %d KB\n", cmd, kb
    else if (kb < 1048576) printf "%s - %.1f MB\n", cmd, kb / 1024
    else printf "%s - %.2f GB\n", cmd, kb / 1048576
  }
'
