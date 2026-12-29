#!/usr/bin/env bash
# Exercise m1-nfc.sh without a phone: valid, unsynced, injection, traversal, lowercase, oversize.
set -eu

script=$1
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/cards"
printf 'T2\nT3\n' >"$work/hosts"
printf '<b>literal</b> $(touch %s/pwned)\033[2J\n' "$work" >"$work/cards/T3.txt"
head -c 5000 /dev/zero | tr '\0' x >"$work/cards/T2.txt"
export M1_NFC_HOSTS=$work/hosts M1_NFC_CARDS=$work/cards M1_NFC_OPEN="touch $work/opened"

run() { printf '%s\n' "$2" | bash "$script" "$1" 2>&1; }
fail() {
  echo "FAIL: $*" >&2
  exit 1
}

out=$(run T3 y)
[[ $out == *'T3 (alternate: T3-ssh)'* && $out == *'<b>literal</b> $(touch'* ]] || fail "valid card: $out"
[[ $out != *$'\033'* ]] || fail "escape sequence passed through"
[[ -e $work/opened && ! -e $work/pwned ]] || fail "open/injection"
rm "$work/opened"

out=$(run T3 n)
[[ ! -e $work/opened ]] || fail "opened without confirmation"

rm "$work/cards/T3.txt"
[[ $(run T3 n) == *'No synced card available.'* ]] || fail "unsynced"

[[ $(run T2 n) == *'[truncated]'* ]] || fail "oversize"

for bad in t3 '../hosts' 'T3;id' "\$(touch $work/pwned)" M1 '' "$(printf 'A%.0s' {1..33})"; do
  [[ -z $(run "$bad" y) && ! -e $work/opened && ! -e $work/pwned ]] || fail "rejected id: $bad"
done

M1_NFC_HOSTS=$work/missing
[[ -z $(run T3 y) && ! -e $work/opened ]] || fail "missing allowlist"
echo ok
