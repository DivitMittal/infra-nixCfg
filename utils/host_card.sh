#!/usr/bin/env bash
# Only report switches from a known local checkout. Never infer deployment
# success from build-only, rollback, alternate-target or unfamiliar flags.
card_switch_flags() {
  local flag
  for flag in "$@"; do
    case "$flag" in
    -v | --verbose | --show-trace | --keep-going) ;;
    *) return 1 ;;
    esac
  done
}

card_revision() {
  local rev state
  rev=$(git rev-parse --verify 'HEAD^{commit}') &&
    state=$(git status --porcelain --untracked-files=no) || {
      echo unknown
      return
    }
  [[ -z $state ]] || rev+=-dirty
  printf '%s\n' "$rev"
}

# Private temporary file and same-directory rename keep partially written
# cards out of readers' hands. Metadata failures never undo a good switch.
card_publish() (
  local host=$1 rev=$2 profile=$3 dir="$HOME/Sync/HostCards" tmp stamp
  [[ $(hostname -s) == L1 ]] || return 0
  [[ $host =~ ^[[:alnum:]][[:alnum:]_-]*$ ]] || return 1
  [[ $rev == "$(card_revision)" ]] || rev=unknown
  umask 077
  mkdir -p "$dir" && [[ ! -L $dir && ! -d $dir/$host.txt ]] || return 1
  tmp=$(mktemp "$dir/.${host}.XXXXXX") || return 1
  trap 'rm -f "$tmp"' EXIT
  stamp=$(date -u +%Y-%m-%dT%H:%M:%SZ) &&
    printf 'host=%s\nrevision=%s\nlast_success=%s\nprofile=%s\n' "$host" "$rev" "$stamp" "$profile" >"$tmp" &&
    mv -f "$tmp" "$dir/$host.txt"
)
