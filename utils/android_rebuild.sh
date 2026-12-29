#!/usr/bin/env bash
# Run the pinned nix-android CLI with an optional throwaway GitHub netrc scoped
# strictly to api.github.com so nix-android's bare curl avoids the 60 req/h
# unauthenticated limit without leaking the PAT to APK hosts or the repo.
#
#   utils/android_rebuild.sh [nix-android args...]
set -euo pipefail

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if token=$(gh auth token 2>/dev/null) && [ -n "$token" ]; then
  umask 077
  printf 'machine api.github.com login x-access-token password %s\n' "$token" >"$tmp/netrc"
  printf 'netrc-optional\nnetrc-file = "%s"\n' "$tmp/netrc" >"$tmp/.curlrc"
  export CURL_HOME="$tmp"
fi

nix run .#android-rebuild -- "$@"
