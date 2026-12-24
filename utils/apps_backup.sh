#!/usr/bin/env bash
# Snapshot installed macOS applications into hosts/darwin/<host>/programs/bak/.
#
#   utils/apps_backup.sh
set -euo pipefail

repo_dir="${DEVSHELL_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
bak_dir="$repo_dir/hosts/darwin/$(hostname)/programs/bak"
if [ ! -d "$bak_dir" ]; then
  echo "Backup directory doesn't exist: $bak_dir" >&2
  exit 1
fi

file="$bak_dir/apps_$(date +%b%y).txt"
/usr/bin/env ls /Applications/ >"$file"
/usr/bin/env ls "$HOME/Applications/Home Manager Apps/" >>"$file"
