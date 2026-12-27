#!/usr/bin/env bash
# Termux Launcher caches stock-Termux X11 wrappers if it starts before the Nix
# profile exists, and keeps them until its version changes. Invalidate only that
# generated cache, never settings or another Termux:X11 installation. The app
# regenerates it on the next launch.
set -eu

prefix=$1
server=$prefix/bin/termux-x11
marker=$prefix/libexec/termux-launcher/x11/.installed
profile=$prefix/nix/var/nix/profiles/per-user/nix-on-droid/profile

if [ -L "$profile" ] && [ ! -e "$prefix/bin/bash" ] &&
  [ -f "$server" ] && [ ! -L "$server" ] &&
  [ -f "$marker" ] && [ ! -L "$marker" ] &&
  [ "$(head -n 1 "$server")" = "#!$prefix/bin/bash" ] &&
  [ "$(head -n 2 "$server" | tail -n 1)" = '# written by termux-launcher — do not edit; the launcher rewrites it' ] &&
  grep -Eqx '# written by termux-launcher v[0-9]+ com\.termux\.launcher\.nix' "$marker"; then
  # Clear the marker first, then remove the bad entry point so starting a GUI
  # app in an already-open launcher reruns the installer as well.
  rm -- "$marker" "$server"
fi
