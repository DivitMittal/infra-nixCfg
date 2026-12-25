#!/usr/bin/env bash
# Shared host resolution, flake pinning, and SSH/WSL transport helpers for
# utils/win/*.sh and utils/win_deploy.sh.
#
# Optional pre-resolved environment variables (set by win_deploy.sh so child
# scripts do not re-archive or re-evaluate the flake):
#   WIN_DEPLOY_ROOT      Repo root path
#   WIN_DEPLOY_REV       Pinned git commit SHA
#   WIN_DEPLOY_SRC       Store path of pinned repo source
#   WIN_DEPLOY_SECRETS   Store path of infra-nixCfg-secrets
#   WIN_DEPLOY_QUANT     Store path of quant-nixCfg
#   WIN_DEPLOY_WIN_USER  Windows username from winConfigurations.<attr>
#   WIN_DEPLOY_WSL_USER  WSL default username from nixosConfigurations.<attr>
#   WIN_DEPLOY_HAS_HOME  "true" or "false"

# shellcheck disable=SC2034 # Variables defined here are read by sourcing scripts.
win_require_pos_int() {
  local name="$1" val="$2"
  case "$val" in
  '' | *[!0-9]*)
    echo "win-deploy: $name must be a positive integer (got '$val')" >&2
    exit 2
    ;;
  esac
  if [ "$val" -le 0 ]; then
    echo "win-deploy: $name must be > 0 (got '$val')" >&2
    exit 2
  fi
}

# shellcheck disable=SC2034
win_resolve_host() {
  host="$1"
  # winConfigurations keys are lowercased Windows hostnames (hosts/win/enum.nix).
  win_attr=$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]')
  distro="NixOS"
  case "$host" in
  L2)
    ssh_host="192.168.2.6" # R1 router reservation
    wsl_attr="L2W"
    ;;
  L1)
    ssh_host="192.168.2.4" # R1 router reservation
    wsl_attr="WSL"
    ;;
  *)
    if [ -n "${WIN_DEPLOY_HOST:-}" ]; then
      ssh_host="$WIN_DEPLOY_HOST"
      wsl_attr="${host}W"
    else
      echo "win-deploy: unknown host '$host'" >&2
      exit 2
    fi
    ;;
  esac

  ssh_host="${WIN_DEPLOY_HOST:-$ssh_host}"
  distro="${WIN_DEPLOY_DISTRO:-$distro}"
  wsl_attr="${WIN_DEPLOY_WSL_ATTR:-$wsl_attr}"
  win_attr="${WIN_DEPLOY_WIN_ATTR:-$win_attr}"
}

# shellcheck disable=SC2034
win_resolve_flake_meta() {
  local warn_dirty="${1:-1}"
  # Short connect-timeout so offline LAN caches (e.g. Attic on T3 when off) fail
  # over quickly instead of stalling for 5s x 5 retries on every nix invocation.
  nix_local_opts=(--option connect-timeout 3)

  if [ -n "${WIN_DEPLOY_ROOT:-}" ] && [ -n "${WIN_DEPLOY_REV:-}" ]; then
    root="$WIN_DEPLOY_ROOT"
    rev="$WIN_DEPLOY_REV"
  else
    root=$(git rev-parse --show-toplevel)
    rev=$(git -C "$root" rev-parse HEAD)
    if [ "$warn_dirty" -eq 1 ] && [ -n "$(git -C "$root" status --porcelain)" ]; then
      echo "win-deploy: deploying $rev; uncommitted changes are not included" >&2
    fi
  fi

  if [ -n "${WIN_DEPLOY_SRC:-}" ] && [ -n "${WIN_DEPLOY_SECRETS:-}" ] && [ -n "${WIN_DEPLOY_QUANT:-}" ]; then
    src="$WIN_DEPLOY_SRC"
    secrets="$WIN_DEPLOY_SECRETS"
    quant="$WIN_DEPLOY_QUANT"
  else
    local archive
    # Copy the pinned source and private inputs into the local store so
    # nix-store --export succeeds (a fresh rev otherwise fails as invalid).
    archive=$(nix "${nix_local_opts[@]}" flake archive --json "git+file://$root?rev=$rev")
    src=$(jq -r .path <<<"$archive")
    secrets=$(jq -r '.inputs["infra-nixCfg-secrets"].path' <<<"$archive")
    # Also private, and the distro has no GitHub key: ship it like the secrets.
    quant=$(jq -r '.inputs["quant-nixCfg"].path' <<<"$archive")
  fi

  if [ -n "${WIN_DEPLOY_WIN_USER:-}" ] && [ -n "${WIN_DEPLOY_WSL_USER:-}" ] && [ -n "${WIN_DEPLOY_HAS_HOME:-}" ]; then
    win_user="$WIN_DEPLOY_WIN_USER"
    wsl_user="$WIN_DEPLOY_WSL_USER"
    has_home="$WIN_DEPLOY_HAS_HOME"
  else
    local meta
    # Derive Windows and WSL usernames from the pinned flake so host configs stay
    # the single source of truth.
    meta=$(nix "${nix_local_opts[@]}" eval --json \
      --override-input infra-nixCfg-secrets "path:$secrets" \
      "path:$src#." \
      --apply "f: { winUser = f.winConfigurations.\"$win_attr\".config.win.user.name; wslUser = f.nixosConfigurations.\"$wsl_attr\".config.wsl.defaultUser; hasHome = f.homeConfigurations ? \"$wsl_attr\"; }")
    win_user=$(jq -r .winUser <<<"$meta")
    wsl_user=$(jq -r .wslUser <<<"$meta")
    has_home=$(jq -r .hasHome <<<"$meta")
  fi

  if [ -z "$win_user" ] || [ "$win_user" = "null" ] || [ -z "$wsl_user" ] || [ "$wsl_user" = "null" ]; then
    echo "win-deploy: failed to resolve users for $host (win_attr=$win_attr, wsl_attr=$wsl_attr)" >&2
    exit 1
  fi

  target="${win_user}@${ssh_host}"
  ssh_key="${WIN_DEPLOY_SSH_KEY:-$HOME/.ssh/agenix/id_ed25519}"
  ssh_opts=(-o BatchMode=yes -o ServerAliveInterval=15 -o StrictHostKeyChecking=accept-new -i "$ssh_key" -o IdentitiesOnly=yes)
  # The fresh distro has flakes off, and nixos-rebuild only takes --option.
  nix_flags="--option experimental-features 'nix-command flakes' --option accept-flake-config false --option connect-timeout 3 --override-input infra-nixCfg-secrets path:$secrets --override-input quant-nixCfg path:$quant"
}

win_export_meta() {
  export WIN_DEPLOY_ROOT="$root"
  export WIN_DEPLOY_REV="$rev"
  export WIN_DEPLOY_SRC="$src"
  export WIN_DEPLOY_SECRETS="$secrets"
  export WIN_DEPLOY_QUANT="$quant"
  export WIN_DEPLOY_WIN_USER="$win_user"
  export WIN_DEPLOY_WSL_USER="$wsl_user"
  export WIN_DEPLOY_HAS_HOME="$has_home"
}

# shellcheck disable=SC2029 # Callers intentionally pass client-expanded remote commands.
remote() { ssh "${ssh_opts[@]}" "$target" "$@"; }

# Run a command as root in the distro. sh -c, not -lc: a login shell prints
# NixOS-WSL's welcome banner into the output.
in_wsl() { remote "wsl -d $distro -u root -- /bin/sh -c \"PATH=/run/current-system/sw/bin; $1\""; }

win_import_flake_to_wsl() {
  echo "win-deploy: importing $rev into $host's $distro store..."
  nix-store --export "$src" "$secrets" "$quant" | in_wsl "nix-store --import >/dev/null"
}

win_require_console_user() {
  local console_user
  console_user=$(remote 'powershell -NoProfile -NonInteractive -Command "(Get-CimInstance Win32_ComputerSystem).UserName"' | tr -d '\r' | tail -1)
  if [ "${console_user##*\\}" != "$win_user" ]; then
    echo "win-deploy: $win_user must be logged on at $host's console (found '${console_user:-nobody}')" >&2
    exit 1
  fi
}
