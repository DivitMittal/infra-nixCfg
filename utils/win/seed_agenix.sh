#!/usr/bin/env bash
# Seed a Windows host's WSL user agenix identities (~/.ssh/agenix/{id_mlkem,id_ed25519})
# from Bitwarden Secrets Manager (bws), piped over stdin so keys never touch argv,
# logs, or the Nix store. Idempotent: exits 0 if both files already exist and are non-empty.
#
#   utils/win/seed_agenix.sh <host>
set -euo pipefail

win_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=win/common.sh
source "$win_dir/common.sh"

if [ "$#" -ne 1 ] || [[ "$1" == -* ]]; then
  echo "usage: seed_agenix.sh <host>" >&2
  exit 2
fi

win_resolve_host "$1"
win_resolve_flake_meta 0

dir=".ssh/agenix"
if remote "wsl -d $distro -u $wsl_user -- /bin/sh -s" <<<"[ -s \"\$HOME/$dir/id_mlkem\" ] && [ -s \"\$HOME/$dir/id_ed25519\" ]"; then
  exit 0
fi

echo "win-deploy: seeding $wsl_user's agenix identities from bws..."
if ! secrets_json=$(bws secret list -o json); then
  echo "win-deploy: bws failed; cannot seed the agenix identities" >&2
  exit 1
fi
mlkem=$(jq -r '.[] | select(.key == "AGE_IDENTITY_MLKEM") | .value | @base64' <<<"$secrets_json")
ed25519=$(jq -r '.[] | select(.key == "AGE_IDENTITY_ED25519_B64") | .value' <<<"$secrets_json")
if [ -z "$mlkem" ] || [ -z "$ed25519" ]; then
  echo "win-deploy: AGE_IDENTITY_MLKEM or AGE_IDENTITY_ED25519_B64 is missing from bws" >&2
  exit 1
fi

remote "wsl -d $distro -u $wsl_user -- /bin/sh -eu" <<EOF
export PATH=/run/current-system/sw/bin
umask 077
mkdir -p "\$HOME/$dir"
cd "\$HOME/$dir"
base64 -d >id_mlkem.tmp <<'KEY'
$mlkem
KEY
base64 -d >id_ed25519.tmp <<'KEY'
$ed25519
KEY
chmod 600 id_mlkem.tmp id_ed25519.tmp
mv -f id_mlkem.tmp id_mlkem
mv -f id_ed25519.tmp id_ed25519
EOF
