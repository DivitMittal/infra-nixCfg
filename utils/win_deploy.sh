#!/usr/bin/env bash
# Deploy a Windows host's NixOS-WSL distro and its nix-win configuration from
# a workstation, over the Windows host's own OpenSSH server.
#
#   win-deploy L2                 # rebuild L2W, then nix-win switch for l2
#   win-deploy L2 --wsl-only      # only the NixOS-WSL distro
#   win-deploy L2 --win-only      # only nix-win
#   win-deploy L2 --build         # nix-win build, no activation
#   win-deploy L2 --upgrade       # deploy, then upgrade Windows packages (Scoop, WinGet, Store)
#   win-deploy L2 --upgrade-only  # only upgrade Windows packages (Scoop, WinGet, Store)
#
# Composable sub-commands live under utils/win/:
#   seed_agenix.sh  seed WSL agenix identities from bws over stdin
#   wsl_deploy.sh   import pinned flake, rebuild NixOS-WSL, activate Home Manager
#   run_task.sh     stage and run task.ps1 / nix-win.ps1 / upgrade.ps1
#
# Environment overrides:
#   WIN_DEPLOY_SSH_KEY         SSH private key (default: ~/.ssh/agenix/id_ed25519)
#   WIN_DEPLOY_STALL_TIMEOUT   Seconds with no log growth before failing (default: 300; 600 with upgrades)
#   WIN_DEPLOY_POLL_INTERVAL   Seconds between log/status polls (default: 5)
#   WIN_DEPLOY_MAX_WAIT        Overall nix-win timeout in seconds (default: 3600)
#   WIN_DEPLOY_HOST            Override target SSH host/IP
#   WIN_DEPLOY_DISTRO          Override WSL distro name (default: NixOS)
#   WIN_DEPLOY_WSL_ATTR        Override nixosConfigurations attribute
#   WIN_DEPLOY_WIN_ATTR        Override winConfigurations attribute
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
win_dir="$script_dir/win"
# shellcheck source=win/common.sh
source "$win_dir/common.sh"

usage() {
  echo "usage: win-deploy <host> [--wsl-only|--win-only|--build|--upgrade-only] [--upgrade]" >&2
  exit 2
}

[ "$#" -ge 1 ] || usage
host="$1"
case "$host" in
-*) usage ;;
esac
shift

mode=""
upgrade_flag=0
while [ "$#" -gt 0 ]; do
  case "$1" in
  --wsl-only | --win-only | --build | --upgrade-only)
    if [ -n "$mode" ]; then
      echo "win-deploy: cannot combine $mode with $1" >&2
      exit 2
    fi
    mode="$1"
    ;;
  --upgrade)
    upgrade_flag=1
    ;;
  *)
    usage
    ;;
  esac
  shift
done

mode="${mode:-all}"
if [ "$upgrade_flag" -eq 1 ]; then
  case "$mode" in
  --wsl-only | --build | --upgrade-only)
    echo "win-deploy: cannot combine $mode with --upgrade" >&2
    exit 2
    ;;
  esac
fi

run_upgrade=0
if [ "$upgrade_flag" -eq 1 ] || [ "$mode" = --upgrade-only ]; then
  run_upgrade=1
fi

win_resolve_host "$host"
if [ "$mode" = --upgrade-only ]; then
  win_resolve_flake_meta 0
else
  win_resolve_flake_meta 1
fi
win_export_meta

task_args=()
if [ "$mode" != --upgrade-only ]; then
  win_import_flake_to_wsl

  if [ "$mode" = all ] || [ "$mode" = --wsl-only ]; then
    WIN_DEPLOY_SKIP_IMPORT=1 "$win_dir/wsl_deploy.sh" "$host"
  fi
  [ "$mode" = --wsl-only ] && exit 0

  # nix-win builds by itself through `wsl.exe -u <user>`; it can't take
  # --override-input, so build the config first with the override (as that
  # user), leaving nothing for nix-win to fetch.
  echo "win-deploy: building winConfigurations.$win_attr..."
  remote "wsl -d $distro -u $wsl_user -- /bin/sh -c \"PATH=/run/current-system/sw/bin; nix build --no-link $nix_flags path:$src#winConfigurations.$win_attr.config.system.build.toplevel\""

  nixwin_rev=$(jq -r '.nodes["nix-win"].locked.rev' "$root/flake.lock")
  cli=$(in_wsl "nix build --no-link --print-out-paths --option connect-timeout 3 --extra-experimental-features 'nix-command flakes' github:jacobbrugh/nix-win/$nixwin_rev#nix-win" | tr -d '\r' | tail -1)

  command="switch"
  [ "$mode" = --build ] && command="build"
  task_args+=(--nix-win "$cli" "$command")
fi

if [ "$run_upgrade" -eq 1 ]; then
  task_args+=(--upgrade)
fi

exec "$win_dir/run_task.sh" "$host" "${task_args[@]}"
