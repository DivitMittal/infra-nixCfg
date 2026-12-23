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
# Environment overrides:
#   WIN_DEPLOY_SSH_KEY         SSH private key (default: ~/.ssh/agenix/id_ed25519)
#   WIN_DEPLOY_STALL_TIMEOUT   Seconds with no log growth before failing (default: 300; 600 with upgrades)
#   WIN_DEPLOY_POLL_INTERVAL   Seconds between log/status polls (default: 5)
#   WIN_DEPLOY_MAX_WAIT        Overall nix-win timeout in seconds (default: 3600)
#   WIN_DEPLOY_HOST            Override target SSH host/IP
#   WIN_DEPLOY_DISTRO          Override WSL distro name (default: NixOS)
#   WIN_DEPLOY_WSL_ATTR        Override nixosConfigurations attribute
#   WIN_DEPLOY_WIN_ATTR        Override winConfigurations attribute
#
# Why not deploy-rs: the SSH target is Windows, which has no Nix to receive a
# closure.
#
# Why a scheduled task: nix-win copies its build output from the distro's
# \\wsl.localhost share, which an OpenSSH session can't see. A task running
# as the logged-on user (interactive, highest run level) can, and is elevated
# for nix-win's machine-scope registry writes. So that user must be logged on.
# Registered via PowerShell Register-ScheduledTask (with AllowStartIfOnBatteries
# and DontStopIfGoingOnBatteries for laptops) and launched under headless
# conhost.exe so clicking the desktop cannot freeze stdout via QuickEdit mode.
#
# Why the store import: the flake has a private input (infra-nixCfg-secrets)
# that WSL can't fetch without GitHub credentials. The committed flake source
# and that input are exported from this machine's store and imported into
# the distro, and every build overrides the input with the imported copy.
set -euo pipefail

usage() {
  echo "usage: win-deploy <host> [--wsl-only|--win-only|--build|--upgrade-only] [--upgrade]" >&2
  exit 2
}

require_pos_int() {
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

## Per-host transport settings (usernames are derived from the flake below).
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

default_stall_timeout=300
if [ "$run_upgrade" -eq 1 ]; then
  default_stall_timeout=600
fi
stall_timeout="${WIN_DEPLOY_STALL_TIMEOUT:-$default_stall_timeout}"
poll_interval="${WIN_DEPLOY_POLL_INTERVAL:-5}"
max_wait="${WIN_DEPLOY_MAX_WAIT:-3600}"
require_pos_int WIN_DEPLOY_STALL_TIMEOUT "$stall_timeout"
require_pos_int WIN_DEPLOY_POLL_INTERVAL "$poll_interval"
require_pos_int WIN_DEPLOY_MAX_WAIT "$max_wait"

## Pin the committed tree: uncommitted edits are not deployed.
root=$(git rev-parse --show-toplevel)
rev=$(git -C "$root" rev-parse HEAD)
if [ "$mode" != --upgrade-only ] && [ -n "$(git -C "$root" status --porcelain)" ]; then
  echo "win-deploy: deploying $rev; uncommitted changes are not included" >&2
fi

# Short connect-timeout so offline LAN caches (e.g. Attic on T3 when off) fail
# over quickly instead of stalling for 5s x 5 retries on every nix invocation.
nix_local_opts=(--option connect-timeout 3)

# `--dry-run` only computes paths; without it the source and inputs are
# actually copied into the local store, which the nix-store --export below
# needs (a fresh rev otherwise fails with "path ... is not valid").
archive=$(nix "${nix_local_opts[@]}" flake archive --json "git+file://$root?rev=$rev")
src=$(jq -r .path <<<"$archive")
secrets=$(jq -r '.inputs["infra-nixCfg-secrets"].path' <<<"$archive")
# Also private, and the distro has no GitHub key: ship it like the secrets.
quant=$(jq -r '.inputs["quant-nixCfg"].path' <<<"$archive")

# Derive Windows and WSL usernames from the pinned flake so host configs stay
# the single source of truth.
meta=$(nix "${nix_local_opts[@]}" eval --json \
  --override-input infra-nixCfg-secrets "path:$secrets" \
  "path:$src#." \
  --apply "f: { winUser = f.winConfigurations.\"$win_attr\".config.win.user.name; wslUser = f.nixosConfigurations.\"$wsl_attr\".config.wsl.defaultUser; hasHome = f.homeConfigurations ? \"$wsl_attr\"; }")
win_user=$(jq -r .winUser <<<"$meta")
wsl_user=$(jq -r .wslUser <<<"$meta")
has_home=$(jq -r .hasHome <<<"$meta")
if [ -z "$win_user" ] || [ "$win_user" = "null" ] || [ -z "$wsl_user" ] || [ "$wsl_user" = "null" ]; then
  echo "win-deploy: failed to resolve users for $host (win_attr=$win_attr, wsl_attr=$wsl_attr)" >&2
  exit 1
fi

target="${win_user}@${ssh_host}"
ssh_key="${WIN_DEPLOY_SSH_KEY:-$HOME/.ssh/agenix/id_ed25519}"
ssh_opts=(-o BatchMode=yes -o ServerAliveInterval=15 -o StrictHostKeyChecking=accept-new -i "$ssh_key" -o IdentitiesOnly=yes)
# shellcheck disable=SC2029 # Callers intentionally pass client-expanded remote commands.
remote() { ssh "${ssh_opts[@]}" "$target" "$@"; }
# Run a command as root in the distro. sh -c, not -lc: a login shell prints
# NixOS-WSL's welcome banner into the output.
in_wsl() { remote "wsl -d $distro -u root -- /bin/sh -c \"PATH=/run/current-system/sw/bin; $1\""; }

# Home Manager's agenix needs this machine's identities. They live in Bitwarden
# Secrets Manager; seed them once, over stdin so they never reach argv, a log
# or the store.
seed_agenix_identities() {
  local dir=".ssh/agenix" secrets_json mlkem ed25519
  if remote "wsl -d $distro -u $wsl_user -- /bin/sh -s" <<EOF; then
[ -s "\$HOME/$dir/id_mlkem" ] && [ -s "\$HOME/$dir/id_ed25519" ]
EOF
    return 0
  fi

  echo "win-deploy: seeding $wsl_user's agenix identities from bws..."
  if ! secrets_json=$(bws secret list -o json); then
    echo "win-deploy: bws failed; cannot seed the agenix identities" >&2
    return 1
  fi
  mlkem=$(jq -r '.[] | select(.key == "AGE_IDENTITY_MLKEM") | .value | @base64' <<<"$secrets_json")
  ed25519=$(jq -r '.[] | select(.key == "AGE_IDENTITY_ED25519_B64") | .value' <<<"$secrets_json")
  if [ -z "$mlkem" ] || [ -z "$ed25519" ]; then
    echo "win-deploy: AGE_IDENTITY_MLKEM or AGE_IDENTITY_ED25519_B64 is missing from bws" >&2
    return 1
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
}

if [ "$mode" != --upgrade-only ]; then
  # The fresh distro has flakes off, and nixos-rebuild only takes --option.
  nix_flags="--option experimental-features 'nix-command flakes' --option accept-flake-config false --option connect-timeout 3 --override-input infra-nixCfg-secrets path:$secrets --override-input quant-nixCfg path:$quant"

  echo "win-deploy: importing $rev into $host's $distro store..."
  nix-store --export "$src" "$secrets" "$quant" | in_wsl "nix-store --import >/dev/null"

  if [ "$mode" = all ] || [ "$mode" = --wsl-only ]; then
    echo "win-deploy: switching $distro to .#$wsl_attr..."
    in_wsl "nixos-rebuild switch $nix_flags --flake path:$src#$wsl_attr"
    if [ "$has_home" = "true" ]; then
      seed_agenix_identities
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
  fi

  [ "$mode" = --wsl-only ] && exit 0

  ## nix-win builds by itself through `wsl.exe -u <user>`; it can't take
  ## --override-input, so the switch below builds the config first with the
  ## override (as that user), which leaves nothing for nix-win to fetch.
  echo "win-deploy: building winConfigurations.$win_attr..."
  remote "wsl -d $distro -u $wsl_user -- /bin/sh -c \"PATH=/run/current-system/sw/bin; nix build --no-link $nix_flags path:$src#winConfigurations.$win_attr.config.system.build.toplevel\""

  nixwin_rev=$(jq -r '.nodes["nix-win"].locked.rev' "$root/flake.lock")
  cli=$(in_wsl "nix build --no-link --print-out-paths --option connect-timeout 3 --extra-experimental-features 'nix-command flakes' github:jacobbrugh/nix-win/$nixwin_rev#nix-win" | tr -d '\r' | tail -1)

  command="switch"
  [ "$mode" = --build ] && command="build"
fi

console_user=$(remote 'powershell -NoProfile -NonInteractive -Command "(Get-CimInstance Win32_ComputerSystem).UserName"' | tr -d '\r' | tail -1)
if [ "${console_user##*\\}" != "$win_user" ]; then
  echo "win-deploy: $win_user must be logged on at $host's console (found '${console_user:-nobody}')" >&2
  exit 1
fi

## Stage the CLI, runner, and task helper on the Windows disk (through the
## distro's /mnt/c), then run the runner as a task in the user's session.
stage="/mnt/c/Users/$win_user/AppData/Local/nix-win/deploy"
stage_win="C:\\Users\\$win_user\\AppData\\Local\\nix-win\\deploy"
stage_cmd="mkdir -p $stage && rm -f $stage/done $stage/log.txt $stage/run.ps1 $stage/task.ps1"
if [ "$mode" != --upgrade-only ]; then
  stage_cmd="$stage_cmd && cp -f $cli/nix-win.ps1 $stage/nix-win.ps1"
fi
stage_cmd="$stage_cmd && cat > $stage/run.ps1"

{
  cat <<EOF
\$ErrorActionPreference = 'Stop'
\$code = 1
Start-Transcript -Path '$stage_win\\log.txt' -Force | Out-Null
EOF

  if [ "$run_upgrade" -eq 1 ]; then
    cat <<'EOF'

function Invoke-StreamedCommand {
  param(
    [Parameter(Mandatory = $true)][string]$Command,
    [string[]]$Arguments = @(),
    [string]$StdInText
  )
  $ErrorActionPreference = 'Continue'
  $PSNativeCommandUseErrorActionPreference = $false
  try {
    $global:LASTEXITCODE = 0
    $emit = {
      $text = if ($_ -is [string]) {
        $_
      } elseif ($_ -is [System.Management.Automation.ErrorRecord]) {
        $_.ToString()
      } else {
        ($_ | Out-String).TrimEnd("`r", "`n")
      }
      foreach ($line in ($text -split "`r?`n")) {
        if ($line -notmatch '^\s*[-\\|/]\s*$') {
          Write-Host $line
        }
      }
    }
    if ($PSBoundParameters.ContainsKey('StdInText')) {
      $StdInText | & $Command @Arguments 2>&1 | ForEach-Object $emit
    } else {
      & $Command @Arguments 2>&1 | ForEach-Object $emit
    }
    if ($null -eq $LASTEXITCODE) { return 0 }
    return [int]$LASTEXITCODE
  } catch {
    Write-Host "ERROR: $_"
    return 1
  }
}

function Invoke-WindowsUpgrades {
  $ErrorActionPreference = 'Continue'
  $PSNativeCommandUseErrorActionPreference = $false
  $failedSteps = New-Object System.Collections.Generic.List[string]

  Write-Host '=== [1/3] Scoop upgrade ==='
  $scoopCmd = Get-Command scoop -ErrorAction SilentlyContinue
  if (-not $scoopCmd) {
    Write-Host 'scoop not found; skipping.'
  } else {
    $scoopFailed = $false
    # openssh stays held so sshd is not disrupted mid-deploy; scoop update --all respects holds.
    $scoopSteps = @(
      @{ Label = 'scoop update'; Args = @('update') },
      @{ Label = 'scoop update --all'; Args = @('update', '--all') },
      @{ Label = 'scoop cleanup --all'; Args = @('cleanup', '--all') },
      @{ Label = 'scoop cache rm *'; Args = @('cache', 'rm', '*') }
    )
    foreach ($s in $scoopSteps) {
      Write-Host "--> $($s.Label)"
      $rc = Invoke-StreamedCommand -Command $scoopCmd.Source -Arguments $s.Args
      if ($rc -ne 0) {
        Write-Host "WARN: $($s.Label) exited with code $rc"
        $scoopFailed = $true
      }
    }
    if ($scoopFailed) {
      $failedSteps.Add('scoop')
    }
  }

  Write-Host '=== [2/3] WinGet upgrade ==='
  $wingetCmd = Get-Command winget -ErrorAction SilentlyContinue
  if (-not $wingetCmd) {
    Write-Host 'winget not found; skipping.'
  } else {
    $wingetFailed = $false
    $tempPins = New-Object System.Collections.Generic.List[string]
    try {
      Write-Host '--> winget source update --disable-interactivity'
      $srcRc = Invoke-StreamedCommand -Command $wingetCmd.Source -Arguments @('source', 'update', '--disable-interactivity')
      if ($srcRc -ne 0) {
        Write-Host ("WARN: winget source update exited with code {0} (0x{1:X8})" -f $srcRc, ($srcRc -band 0xFFFFFFFF))
        $wingetFailed = $true
      }

      # Temporarily pin any WinGet-managed OpenSSH package so sshd is not killed mid-deploy.
      $existingPinsText = (& $wingetCmd.Source pin list --accept-source-agreements --disable-interactivity 2>&1 | Out-String)
      $global:LASTEXITCODE = 0
      $opensshLines = & $wingetCmd.Source list --query openssh --accept-source-agreements --disable-interactivity 2>&1
      if ($LASTEXITCODE -eq 0) {
        foreach ($line in $opensshLines) {
          $s = "$line"
          if ($s -match '(?i)\b([A-Za-z0-9_-]+\.[A-Za-z0-9_.-]*openssh[A-Za-z0-9_.-]*|[A-Za-z0-9_.-]*openssh[A-Za-z0-9_.-]*\.[A-Za-z0-9_.-]+)\b') {
            $pkgId = $Matches[1]
            if ($existingPinsText -notmatch [regex]::Escape($pkgId) -and -not $tempPins.Contains($pkgId)) {
              Write-Host "Temporarily pinning WinGet package '$pkgId' to protect SSH session..."
              $pinRc = Invoke-StreamedCommand -Command $wingetCmd.Source -Arguments @('pin', 'add', '--id', $pkgId, '--exact', '--accept-source-agreements', '--disable-interactivity')
              if ($pinRc -eq 0) {
                $tempPins.Add($pkgId)
              }
            }
          }
        }
      }

      Write-Host '--> winget upgrade --all --accept-source-agreements --accept-package-agreements --silent --disable-interactivity'
      $wgRc = Invoke-StreamedCommand -Command $wingetCmd.Source -Arguments @(
        'upgrade', '--all',
        '--accept-source-agreements',
        '--accept-package-agreements',
        '--silent',
        '--disable-interactivity'
      )
      # Benign WinGet no-op codes:
      #   0x8A15002B (-1978335189): APPINSTALLER_CLI_ERROR_UPDATE_NOT_APPLICABLE
      #   0x8A150014 (-1978335212): APPINSTALLER_CLI_ERROR_NO_APPLICATIONS_FOUND
      #   0x8A150061 (-1978335135): APPINSTALLER_CLI_ERROR_PACKAGE_ALREADY_INSTALLED
      $benignWingetCodes = @(0, -1978335189, -1978335212, -1978335135)
      if ($wgRc -in $benignWingetCodes) {
        if ($wgRc -ne 0) {
          Write-Host ("WinGet reported no applicable upgrades (exit {0} / 0x{1:X8}); treating as up to date." -f $wgRc, ($wgRc -band 0xFFFFFFFF))
        }
      } else {
        Write-Host ("WARN: winget upgrade exited with code {0} (0x{1:X8})" -f $wgRc, ($wgRc -band 0xFFFFFFFF))
        $wingetFailed = $true
      }
    } catch {
      Write-Host "ERROR: WinGet upgrade threw: $_"
      $wingetFailed = $true
    } finally {
      foreach ($pkgId in $tempPins) {
        Write-Host "Removing temporary WinGet pin for '$pkgId'..."
        [void](Invoke-StreamedCommand -Command $wingetCmd.Source -Arguments @('pin', 'remove', '--id', $pkgId, '--exact', '--accept-source-agreements', '--disable-interactivity'))
      }
    }
    if ($wingetFailed) {
      $failedSteps.Add('winget')
    }
  }

  Write-Host '=== [3/3] Microsoft Store upgrade ==='
  $storeCmd = Get-Command store -ErrorAction SilentlyContinue
  if (-not $storeCmd) {
    Write-Host 'store CLI not found; skipping.'
  } else {
    Write-Host '--> store updates --apply'
    # Pipe 'y' + EOF so store CLI can never hang if it ever prompts on stdin.
    $storeRc = Invoke-StreamedCommand -Command $storeCmd.Source -Arguments @('updates', '--apply') -StdInText 'y'
    if ($storeRc -ne 0) {
      Write-Host "WARN: store updates --apply exited with code $storeRc"
      $failedSteps.Add('store')
    }
  }

  if ($failedSteps.Count -gt 0) {
    Write-Host ("=== Windows upgrade finished with failures in: {0} ===" -f ($failedSteps -join ', '))
    return 1
  }
  Write-Host '=== Windows upgrade completed successfully ==='
  return 0
}
EOF
  fi

  cat <<'EOF'

try {
EOF

  if [ "$mode" != --upgrade-only ]; then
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

# Staging task.ps1 avoids nested cmd.exe / PowerShell quoting over SSH and
# keeps ScheduledTasks management, live log streaming, diagnostics, and cleanup
# in plain Windows PowerShell 5.1.
remote "wsl -d $distro -u $wsl_user -- /bin/sh -c \"PATH=/run/current-system/sw/bin; cat > $stage/task.ps1\"" <<'EOF'
param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('start', 'poll', 'diagnose', 'cleanup')]
  [string]$Action,
  [Parameter(Mandatory = $true)]
  [string]$StageDir,
  [string]$WinUser = '',
  [long]$Offset = 0
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$WarningPreference = 'SilentlyContinue'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)

$taskName = 'nix-win-deploy'
$runScript = Join-Path $StageDir 'run.ps1'
$nixWinScript = Join-Path $StageDir 'nix-win.ps1'
$logPath = Join-Path $StageDir 'log.txt'
$donePath = Join-Path $StageDir 'done'

function Get-DeployProcesses {
  $all = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)
  $found = New-Object System.Collections.ArrayList
  $seen = @{}
  foreach ($p in $all) {
    if ($p.ProcessId -eq $PID) { continue }
    if ($p.CommandLine -and ($p.CommandLine -like "*$runScript*" -or $p.CommandLine -like "*$nixWinScript*")) {
      if (-not $seen.ContainsKey($p.ProcessId)) {
        $seen[$p.ProcessId] = $true
        [void]$found.Add($p)
      }
    }
  }
  $idx = 0
  while ($idx -lt $found.Count) {
    $cur = $found[$idx]
    $idx++
    foreach ($child in $all) {
      if ($child.ProcessId -eq $PID) { continue }
      if ($child.ParentProcessId -eq $cur.ProcessId -and -not $seen.ContainsKey($child.ProcessId)) {
        $seen[$child.ProcessId] = $true
        [void]$found.Add($child)
      }
    }
  }
  return @($found)
}

switch ($Action) {
  'start' {
    if (-not $WinUser) { throw 'WinUser is required for -Action start' }

    $existing = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($existing) {
      Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
      Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    }

    # Headless conhost prevents QuickEdit click-freezes while still giving
    # pwsh's Start-Transcript a console buffer to capture native output.
    $actionObj = New-ScheduledTaskAction `
      -Execute 'C:\Windows\System32\conhost.exe' `
      -Argument "--headless pwsh -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$runScript`""
    $principal = New-ScheduledTaskPrincipal `
      -UserId $WinUser `
      -LogonType Interactive `
      -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet `
      -AllowStartIfOnBatteries `
      -DontStopIfGoingOnBatteries `
      -ExecutionTimeLimit (New-TimeSpan -Hours 2)

    Register-ScheduledTask `
      -TaskName $taskName `
      -Action $actionObj `
      -Principal $principal `
      -Settings $settings `
      -Description 'One-shot nix-win deploy launched by utils/win_deploy.sh' `
      -Force | Out-Null
    Start-ScheduledTask -TaskName $taskName
  }

  'poll' {
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    $state = if ($task) { [string]$task.State } else { 'Missing' }

    $doneCode = ''
    if (Test-Path -LiteralPath $donePath) {
      $rawDone = Get-Content -LiteralPath $donePath -Raw -ErrorAction SilentlyContinue
      if ($null -ne $rawDone) {
        $doneCode = ($rawDone -replace '[^0-9\-]', '')
      }
    }

    $logSize = 0L
    $newOffset = $Offset
    $chunkText = ''
    if (Test-Path -LiteralPath $logPath) {
      $fs = [System.IO.File]::Open(
        $logPath,
        [System.IO.FileMode]::Open,
        [System.IO.FileAccess]::Read,
        [System.IO.FileShare]::ReadWrite
      )
      try {
        $logSize = $fs.Length
        if ($logSize -gt $Offset) {
          $maxChunk = 1048576
          $toRead = [int][Math]::Min($logSize - $Offset, $maxChunk)
          $buf = New-Object byte[] $toRead
          [void]$fs.Seek($Offset, [System.IO.SeekOrigin]::Begin)
          $totalRead = 0
          while ($totalRead -lt $toRead) {
            $n = $fs.Read($buf, $totalRead, $toRead - $totalRead)
            if ($n -le 0) { break }
            $totalRead += $n
          }

          $emitLen = $totalRead
          if (-not $doneCode -and ($state -eq 'Running' -or $state -eq 'Queued')) {
            # Flush only complete lines while running so multi-byte UTF-8 and
            # lines are never split mid-write (unless a single line fills the cap).
            $lastNl = -1
            for ($i = $totalRead - 1; $i -ge 0; $i--) {
              if ($buf[$i] -eq 10) {
                $lastNl = $i
                break
              }
            }
            if ($lastNl -ge 0) {
              $emitLen = $lastNl + 1
            } elseif ($totalRead -lt $maxChunk) {
              $emitLen = 0
            }
          }

          if ($emitLen -gt 0) {
            $startIdx = 0
            if ($Offset -eq 0 -and $emitLen -ge 3 -and $buf[0] -eq 0xEF -and $buf[1] -eq 0xBB -and $buf[2] -eq 0xBF) {
              $startIdx = 3
            }
            $chunkText = [System.Text.Encoding]::UTF8.GetString($buf, $startIdx, $emitLen - $startIdx)
            $chunkText = $chunkText -replace "\x00", ''
            $newOffset = $Offset + $emitLen
          }
        }
      } finally {
        $fs.Dispose()
      }
    }

    [Console]::Out.WriteLine("STATE=$state DONE=$doneCode SIZE=$logSize OFFSET=$newOffset")
    if ($chunkText.Length -gt 0) {
      [Console]::Out.Write($chunkText)
    }
  }

  'diagnose' {
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction SilentlyContinue
    Write-Output '=== Scheduled Task ==='
    if ($task -and $info) {
      $resHex = ($info.LastTaskResult -band 0xFFFFFFFF)
      Write-Output ("Name={0} State={1} LastRunTime={2} LastTaskResult=0x{3:X8} ({4})" -f $taskName, $task.State, $info.LastRunTime, $resHex, $info.LastTaskResult)
    } elseif ($task) {
      Write-Output ("Name={0} State={1}" -f $taskName, $task.State)
    } else {
      Write-Output "Task '$taskName' not found."
    }

    Write-Output '=== Deploy Process Tree ==='
    $procs = @(Get-DeployProcesses)
    if ($procs.Count -eq 0) {
      Write-Output '(no matching nix-win deploy processes found)'
    } else {
      foreach ($p in $procs) {
        Write-Output ("PID={0} PPID={1} Name={2} Cmd={3}" -f $p.ProcessId, $p.ParentProcessId, $p.Name, $p.CommandLine)
      }
    }
  }

  'cleanup' {
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    $wasRunning = $false
    if ($task) {
      if ($task.State -eq 'Running') {
        $wasRunning = $true
        Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
      }
      Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    }
    # If the deploy was aborted/stalled before writing `done`, tear down any
    # orphaned child processes (Stop-ScheduledTask alone may not reach children).
    if ($wasRunning -or -not (Test-Path -LiteralPath $donePath)) {
      $procs = @(Get-DeployProcesses)
      [Array]::Reverse($procs)
      foreach ($p in $procs) {
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
      }
    }
  }
}
EOF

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

if [ "$mode" = --upgrade-only ]; then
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
