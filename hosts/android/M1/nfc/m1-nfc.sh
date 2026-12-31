#!/usr/bin/env bash
# NFC host card for M1. MacroDroid runs this through the launcher's RUN_COMMAND
# with the tag's text as $1. Tag content is data and is never executed.
set -u

id=${1-}
hosts=${M1_NFC_HOSTS:?}
cards=${M1_NFC_CARDS:-/android/storage/emulated/0/Sync/HostCards}
open=${M1_NFC_OPEN:-am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p me.leaver.rexpocket}

[[ $id =~ ^[A-Z0-9_-]{1,32}$ ]] || exit 0
grep -qsxF -- "$id" "$hosts" || exit 0

label=$id
[[ $id == T3 ]] && label='T3 (alternate: T3-ssh)'
printf 'RexPocket host: %s\n\n' "$label"
card=$cards/$id.txt
if [[ -f $card && ! -L $card ]]; then
  # Plain text only: strip control characters so the card can't drive the terminal.
  head -c 4096 -- "$card" | LC_ALL=C tr -d '\000-\010\013-\037\177'
  [[ $(wc -c <"$card") -gt 4096 ]] && printf '\n[truncated]'
  printf '\n'
else
  printf 'No synced card available.\n'
fi

read -r -p $'\nOpen RexPocket? [y/N] ' answer || exit 0
[[ $answer =~ ^[Yy]$ ]] || exit 0
# shellcheck disable=SC2086
$open >/dev/null || printf 'Could not open RexPocket.\n'
