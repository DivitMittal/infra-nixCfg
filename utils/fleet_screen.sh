#!/usr/bin/env bash
# Draws the text status page on a Linux console. MON1's panel runs it as
#
#   fleet-screen /run/fleet-status/status.txt > /dev/tty1
#
# It only reads the page that fleet-status wrote last and never queries
# Prometheus. An old page stays up, but under a red line that says how old.
set -euo pipefail

page="$1"
stale_after=180 # seconds; the page is remade every minute

red=$'\e[31m'
plain=$'\e[0m'

draw() {
  local age
  if [[ ! -s $page ]]; then
    printf '%sno status page yet%s\n' "$red" "$plain"
  else
    age=$(($(date +%s) - $(stat -c %Y "$page")))
    if ((age > stale_after)); then
      printf '%sNOT UPDATED for %d min, last page below%s\n' "$red" $((age / 60)) "$plain"
    fi
    # Full blocks touch on a console and run together into one slab.
    sed -E "s/^down: .*|^  .* DOWN  .*/$red&$plain/; s/█/■/g" "$page"
  fi
  printf '\nlog in: Alt+F2\n'
}

# Paint over the last frame instead of clearing it, so the panel never flashes
# and leftover kernel messages go. No cursor, no wrapping of long lines, and the
# web page's red, because the console's own is too dark to read from a distance.
frame=$(draw | sed $'s/$/\e[K/')
printf '\e[?25l\e[?7l\e]P1ff0052\e[H%s\n\e[J' "$frame"
