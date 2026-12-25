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
