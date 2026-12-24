#!/usr/bin/env bash
# Stage and execute a one-shot interactive elevated Scheduled Task on a Windows
# host, streaming its log output until completion, stall, or timeout.
#
#   utils/win/run_task.sh <host> [--nix-win <cli_path> <switch|build>] [--upgrade]
set -euo pipefail

win_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=win/common.sh
source "$win_dir/common.sh"

usage() {
  echo "usage: run_task.sh <host> [--nix-win <cli_path> <switch|build>] [--upgrade]" >&2
  exit 2
}

[ "$#" -ge 1 ] || usage
target_host="$1"
case "$target_host" in
-*) usage ;;
esac
shift

cli=""
command=""
run_upgrade=0
while [ "$#" -gt 0 ]; do
  case "$1" in
  --nix-win)
    [ "$#" -ge 3 ] || usage
    cli="$2"
    command="$3"
    case "$command" in
    switch | build) ;;
    *) usage ;;
    esac
    shift 3
    ;;
  --upgrade)
    run_upgrade=1
    shift
    ;;
  *)
    usage
    ;;
  esac
done

if [ -z "$cli" ] && [ "$run_upgrade" -eq 0 ]; then
  usage
fi

default_stall_timeout=300
if [ "$run_upgrade" -eq 1 ]; then
  default_stall_timeout=600
fi
stall_timeout="${WIN_DEPLOY_STALL_TIMEOUT:-$default_stall_timeout}"
poll_interval="${WIN_DEPLOY_POLL_INTERVAL:-5}"
max_wait="${WIN_DEPLOY_MAX_WAIT:-3600}"
win_require_pos_int WIN_DEPLOY_STALL_TIMEOUT "$stall_timeout"
win_require_pos_int WIN_DEPLOY_POLL_INTERVAL "$poll_interval"
win_require_pos_int WIN_DEPLOY_MAX_WAIT "$max_wait"

win_resolve_host "$target_host"
win_resolve_flake_meta 0
win_require_console_user

# Stage scripts on the Windows disk (through the distro's /mnt/c), then run
# run.ps1 as an interactive elevated Scheduled Task in the user's session so
# nix-win can see \\wsl.localhost and write machine-scope registry keys.
stage="/mnt/c/Users/$win_user/AppData/Local/nix-win/deploy"
stage_win="C:\\Users\\$win_user\\AppData\\Local\\nix-win\\deploy"
stage_cmd="mkdir -p $stage && rm -f $stage/done $stage/log.txt $stage/run.ps1 $stage/task.ps1 $stage/upgrade.ps1"
if [ -n "$cli" ]; then
  stage_cmd="$stage_cmd && cp -f $cli/nix-win.ps1 $stage/nix-win.ps1"
fi
stage_cmd="$stage_cmd && cat > $stage/run.ps1"

{
  cat <<EOF
\$ErrorActionPreference = 'Stop'
\$code = 1
Start-Transcript -Path '$stage_win\\log.txt' -Force | Out-Null
try {
EOF
  if [ "$run_upgrade" -eq 1 ]; then
    cat <<EOF
  . '$stage_win\\upgrade.ps1'
EOF
  fi
  if [ -n "$cli" ]; then
    cat <<EOF
  \$global:LASTEXITCODE = 0
  & '$stage_win\\nix-win.ps1' $command -FlakeUri 'path:$src' -FlakeAttr 'winConfigurations.$win_attr' -WslDistro '$distro' -WslUser '$wsl_user'
  \$code = if (\$LASTEXITCODE) { \$LASTEXITCODE } else { 0 }
EOF
    if [ "$run_upgrade" -eq 1 ]; then
      cat <<'EOF'
  if ($code -eq 0) {
    $code = Invoke-WindowsUpgrades
  }
EOF
    fi
  else
    cat <<'EOF'
  $code = Invoke-WindowsUpgrades
EOF
  fi
  cat <<EOF
} catch {
  Write-Host \$_
  \$code = 1
} finally {
  try { Stop-Transcript | Out-Null } catch {}
  Set-Content -Path '$stage_win\\done' -Value \$code -Encoding Ascii
}
EOF
} | remote "wsl -d $distro -u $wsl_user -- /bin/sh -c \"PATH=/run/current-system/sw/bin; $stage_cmd\""

remote "wsl -d $distro -u $wsl_user -- /bin/sh -c \"PATH=/run/current-system/sw/bin; cat > $stage/task.ps1\"" <"$win_dir/task.ps1"
if [ "$run_upgrade" -eq 1 ]; then
  remote "wsl -d $distro -u $wsl_user -- /bin/sh -c \"PATH=/run/current-system/sw/bin; cat > $stage/upgrade.ps1\"" <"$win_dir/upgrade.ps1"
fi

run_task_ps1() {
  remote "powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"$stage_win\\task.ps1\" -StageDir \"$stage_win\" $*"
}

print_diagnostics() {
  echo "win-deploy: collecting diagnostics from $host..." >&2
  run_task_ps1 "-Action diagnose" >&2 || true
}

task_active=0
# shellcheck disable=SC2329 # Invoked via trap EXIT below.
cleanup() {
  local rc=$?
  if [ "$task_active" -eq 1 ]; then
    task_active=0
    run_task_ps1 "-Action cleanup" >/dev/null 2>&1 ||
      remote "schtasks /delete /f /tn nix-win-deploy >nul 2>&1" || true
  fi
  exit "$rc"
}
trap 'exit 130' INT
trap 'exit 143' TERM
trap cleanup EXIT

if [ -z "$cli" ]; then
  action_label="Windows upgrades"
elif [ "$run_upgrade" -eq 1 ]; then
  action_label="nix-win $command + Windows upgrades"
else
  action_label="nix-win $command"
fi

echo "win-deploy: $action_label on $host (stall timeout: ${stall_timeout}s)..."
task_active=1
run_task_ps1 "-Action start -WinUser \"$win_user\""

start_ts=$(date +%s)
last_growth_ts="$start_ts"
last_size=0
log_offset=0
seen_running=0
gone_without_done=0
ssh_failures=0
bad_polls=0
code=""
last_chunk_ended_nl=1

while true; do
  now=$(date +%s)

  if poll_raw=$(run_task_ps1 "-Action poll -Offset $log_offset" && printf x); then
    ssh_failures=0
  else
    ssh_failures=$((ssh_failures + 1))
    echo "win-deploy: poll SSH error ($ssh_failures/5), retrying..." >&2
    if [ "$ssh_failures" -ge 5 ]; then
      echo "win-deploy: lost SSH connectivity to $host" >&2
      exit 1
    fi
    sleep "$poll_interval"
    continue
  fi

  poll_raw="${poll_raw%x}"
  poll_raw="${poll_raw//$'\r'/}"
  header="${poll_raw%%$'\n'*}"
  if [[ "$poll_raw" == *$'\n'* ]]; then
    chunk="${poll_raw#*$'\n'}"
  else
    chunk=""
  fi

  if [[ "$header" != STATE=* ]]; then
    bad_polls=$((bad_polls + 1))
    echo "win-deploy: unexpected poll output from $host ($bad_polls/5): $header" >&2
    if [ "$bad_polls" -ge 5 ]; then
      print_diagnostics
      exit 1
    fi
    sleep "$poll_interval"
    continue
  fi
  bad_polls=0

  state=""
  done_code=""
  log_size="$last_size"
  new_offset="$log_offset"
  for kv in $header; do
    case "$kv" in
    STATE=*) state="${kv#STATE=}" ;;
    DONE=*) done_code="${kv#DONE=}" ;;
    SIZE=*) log_size="${kv#SIZE=}" ;;
    OFFSET=*) new_offset="${kv#OFFSET=}" ;;
    esac
  done

  if [[ "$new_offset" =~ ^[0-9]+$ ]]; then
    log_offset="$new_offset"
  fi

  if [ -n "$chunk" ]; then
    printf '%s' "$chunk"
    case "$chunk" in
    *$'\n') last_chunk_ended_nl=1 ;;
    *) last_chunk_ended_nl=0 ;;
    esac
  fi

  if [[ "$log_size" =~ ^[0-9]+$ ]] && [ "$log_size" -gt "$last_size" ]; then
    last_size="$log_size"
    last_growth_ts="$now"
  fi

  if [ -n "$done_code" ]; then
    if [[ "$log_size" =~ ^[0-9]+$ ]] && [ "$log_offset" -lt "$log_size" ]; then
      continue
    fi
    code="$done_code"
    break
  fi

  if [ "$state" = "Running" ] || [ "$state" = "Queued" ]; then
    seen_running=1
    gone_without_done=0
  else
    gone_without_done=$((gone_without_done + 1))
    if { [ "$seen_running" -eq 1 ] && [ "$gone_without_done" -ge 2 ]; } ||
      { [ "$seen_running" -eq 0 ] && [ $((now - start_ts)) -ge 30 ]; }; then
      [ "$last_chunk_ended_nl" -eq 0 ] && printf '\n'
      echo "win-deploy: scheduled task exited without writing done (state=$state)" >&2
      print_diagnostics
      exit 1
    fi
  fi

  idle_secs=$((now - last_growth_ts))
  if [ "$idle_secs" -ge "$stall_timeout" ]; then
    [ "$last_chunk_ended_nl" -eq 0 ] && printf '\n'
    echo "win-deploy: stalled — no new output in log.txt for ${idle_secs}s (timeout=${stall_timeout}s)" >&2
    print_diagnostics
    exit 1
  fi

  elapsed=$((now - start_ts))
  if [ "$elapsed" -ge "$max_wait" ]; then
    [ "$last_chunk_ended_nl" -eq 0 ] && printf '\n'
    echo "win-deploy: $action_label did not finish within ${max_wait}s" >&2
    print_diagnostics
    exit 1
  fi

  sleep "$poll_interval"
done

[ "$last_chunk_ended_nl" -eq 0 ] && printf '\n'
if ! [[ "$code" =~ ^-?[0-9]+$ ]]; then
  echo "win-deploy: invalid exit code '$code' read from done file" >&2
  exit 1
fi
exit "$code"
