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
