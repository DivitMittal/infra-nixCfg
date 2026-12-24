#!/usr/bin/env bash
# Deploy a Windows host's NixOS-WSL distro (and its Home Manager profile when
# declared) over the Windows host's OpenSSH server.
#
#   utils/win/wsl_deploy.sh <host>
#
# Set WIN_DEPLOY_SKIP_IMPORT=1 if the caller already imported the pinned flake
# closure into the distro's store.
set -euo pipefail

win_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=win/common.sh
source "$win_dir/common.sh"

if [ "$#" -ne 1 ] || [[ "$1" == -* ]]; then
  echo "usage: wsl_deploy.sh <host>" >&2
  exit 2
fi

win_resolve_host "$1"
win_resolve_flake_meta 1
win_export_meta

if [ "${WIN_DEPLOY_SKIP_IMPORT:-0}" != "1" ]; then
  win_import_flake_to_wsl
fi

echo "win-deploy: switching $distro to .#$wsl_attr..."
in_wsl "nixos-rebuild switch $nix_flags --flake path:$src#$wsl_attr"

if [ "$has_home" = "true" ]; then
  "$win_dir/seed_agenix.sh" "$host"
  echo "win-deploy: switching $wsl_user's Home Manager to .#homeConfigurations.$wsl_attr..."
  remote "wsl -d $distro -u $wsl_user -- /bin/sh -eu" <<EOF
export PATH=/run/current-system/sw/bin
# WSLg sets DISPLAY even when its X server is unreachable, and Home Manager's
# xrdb reload then fails the activation.
unset DISPLAY WAYLAND_DISPLAY
hm=\$(nix build --no-link --print-out-paths $nix_flags path:$src#homeConfigurations.$wsl_attr.activationPackage)
HOME_MANAGER_BACKUP_EXT=hm-bak "\$hm/activate"
EOF
fi
