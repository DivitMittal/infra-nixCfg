#!/usr/bin/env bash
set -eu

repair=$1
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
prefix="$work/termux prefix"
server=$prefix/bin/termux-x11
marker=$prefix/libexec/termux-launcher/x11/.installed
profile=$prefix/nix/var/nix/profiles/per-user/nix-on-droid/profile

mkdir -p "${server%/*}" "${marker%/*}" "${profile%/*}"
ln -s /nix/store/example-profile "$profile"

fixture() {
  printf '%s\n' "#!$1" "$2" >"$server"
  printf '%s\n' "# written by termux-launcher ${3:-v1020 com.termux.launcher.nix}" >"$marker"
}

generated='# written by termux-launcher — do not edit; the launcher rewrites it'
fixture "$prefix/bin/bash" "$generated"
bash "$repair" "$prefix"
test ! -e "$server"
test ! -e "$marker"
bash "$repair" "$prefix"

fixture "$prefix/bin/bash" "$generated" 'v1018 com.termux.launcher.nix'
bash "$repair" "$prefix"
test ! -e "$server"
test ! -e "$marker"

fixture /system/bin/sh "$generated"
bash "$repair" "$prefix"
test -f "$server"
test -f "$marker"

fixture "$prefix/bin/bash" '# A separately installed X11 wrapper'
bash "$repair" "$prefix"
test -f "$server"
test -f "$marker"

fixture "$prefix/bin/bash" "$generated" 'v1020 com.termux'
bash "$repair" "$prefix"
test -f "$server"
test -f "$marker"

fixture "$prefix/bin/bash" "$generated"
rm -- "$profile"
bash "$repair" "$prefix"
test -f "$server"
test -f "$marker"
