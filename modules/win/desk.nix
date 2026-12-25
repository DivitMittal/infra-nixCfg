## Reusable Windows desk daemon module.
## Each entry under `desk.daemons` gets a native PowerShell 7 scheduled task
## running headless in the user's interactive logon session, automatic firewall
## rule and prompt-Block cleanup wiring (when `windot.firewall.enable` is true),
## and a post-switch restart so updated binaries or configs take effect without
## logging out.
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.desk.daemons;
  inbound = lib.filterAttrs (_: d: d.inbound) cfg;
  user = config.win.user.name;
  system32 = "C:\\Windows\\System32";

  psSingleQuote = s: "'${lib.replaceStrings ["'"] ["''"] s}'";

  daemon = types.submodule ({config, ...}: {
    options = {
      executable = mkOption {
        type = types.str;
        description = "Absolute path of the executable the login task runs.";
      };
      arguments = mkOption {
        type = types.str;
        default = "";
        description = "Command-line arguments passed to the executable.";
      };
      environment = mkOption {
        type = types.attrsOf types.str;
        default = {};
        description = "Environment variables set before launching the executable.";
      };
      listener = mkOption {
        type = types.str;
        default = config.executable;
        description = "Absolute path of the executable that accepts inbound traffic.";
      };
      inbound = mkOption {
        type = types.bool;
        default = true;
        description = "Allow inbound traffic to the listener. Turn off for daemons that don't listen.";
      };
      log = mkOption {
        type = types.str;
        description = "Absolute path the daemon's stdout and stderr are appended to.";
      };
      processes = mkOption {
        type = types.listOf types.str;
        default = [];
        description = "Process names stopped before the task restarts.";
      };
      runLevel = mkOption {
        type = types.enum ["Limited" "Highest"];
        default = "Limited";
        description = "Scheduled task privilege level.";
      };
      restartCount = mkOption {
        type = types.int;
        default = 3;
        description = "Number of restart attempts on failure (0 disables automatic restarts).";
      };
      restartIntervalMinutes = mkOption {
        type = types.int;
        default = 1;
        description = "Minutes between automatic restart attempts.";
      };
    };
  });

  registerTaskScript = name: d: let
    environment = lib.concatStrings (lib.mapAttrsToList (key: value: "set ${key}=${value}&& ") d.environment);
    argsPart = lib.optionalString (d.arguments != "") " ${d.arguments}";
    command = ''${environment}"${d.executable}"${argsPart} >> "${d.log}" 2>&1'';
    # A headless conhost gives the console daemon no window at all.
    # powershell -WindowStyle Hidden is ignored when Windows Terminal is the
    # default console host, which left a blank window open while it ran.
    actionExecutable = "${system32}\\conhost.exe";
    actionArguments = ''--headless "${system32}\cmd.exe" /d /s /c "${command}"'';
    restartParams = lib.optionalString (d.restartCount > 0) " -RestartCount ${toString d.restartCount} -RestartInterval (New-TimeSpan -Minutes ${toString d.restartIntervalMinutes})";
  in ''
    $deskLogDir = Split-Path -Parent ${psSingleQuote d.log}
    if ($deskLogDir -and -not (Test-Path -LiteralPath $deskLogDir)) {
        New-Item -ItemType Directory -Path $deskLogDir -Force | Out-Null
    }
    $deskAction = New-ScheduledTaskAction -Execute ${psSingleQuote actionExecutable} -Argument ${psSingleQuote actionArguments}
    $deskTrigger = New-ScheduledTaskTrigger -AtLogOn -User ${psSingleQuote user}
    # Interactive runs the task in the user's desktop session, where desk
    # daemons can capture input and reach the clipboard.
    $deskPrincipal = New-ScheduledTaskPrincipal -UserId ${psSingleQuote user} -LogonType Interactive -RunLevel ${psSingleQuote d.runLevel}
    $deskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew${restartParams}
    Register-ScheduledTask -TaskName ${psSingleQuote name} -TaskPath '\' -Description ${psSingleQuote "${name}, managed by nix-win."} -Action $deskAction -Trigger $deskTrigger -Principal $deskPrincipal -Settings $deskSettings -Force | Out-Null
  '';

  # Starting is not enough: Lan Mouse 0.11 can panic within milliseconds of
  # launch (it posts to its capture thread before that thread has a message
  # queue). conhost still exits 0, so the task's own RestartCount never fires
  # and the daemon stays down until the next logon. Check it survives, and retry.
  restartTaskScript = name: d: let
    processNames = lib.concatMapStringsSep ", " psSingleQuote d.processes;
    waitUntilStopped = ''
      # IgnoreNew drops a start while the previous instance is still winding down.
      for ($deskWait = 0; $deskWait -lt 20 -and (Get-ScheduledTask -TaskName ${psSingleQuote name}).State -eq 'Running'; $deskWait++) {
          Start-Sleep -Milliseconds 250
      }
    '';
  in
    if d.processes == []
    then ''
      Stop-ScheduledTask -TaskName ${psSingleQuote name}
      ${waitUntilStopped}
      Start-ScheduledTask -TaskName ${psSingleQuote name}
    ''
    else ''
      $deskUp = $false
      for ($deskTry = 1; $deskTry -le 5 -and -not $deskUp; $deskTry++) {
          Stop-ScheduledTask -TaskName ${psSingleQuote name}
          Get-Process -Name ${processNames} -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
          ${waitUntilStopped}
          Start-ScheduledTask -TaskName ${psSingleQuote name}
          Start-Sleep -Seconds 4
          $deskUp = @(Get-Process -Name ${processNames} -ErrorAction SilentlyContinue).Count -gt 0
          if (-not $deskUp) {
              Write-Host ${psSingleQuote "nix-win: ${name} exited right after starting, retrying..."} -ForegroundColor Yellow
          }
      }
      if (-not $deskUp) {
          Write-Warning ${psSingleQuote "nix-win: ${name} did not stay running, see ${d.log}"}
      }
    '';
in {
  options.desk = {
    daemons = mkOption {
      type = types.attrsOf daemon;
      default = {};
      description = "Desk daemons run at logon, keyed by scheduled task name.";
    };

    listeners = mkOption {
      type = types.listOf types.str;
      readOnly = true;
      description = "Inbound listener executable paths across desk.daemons that accept inbound traffic.";
    };
  };

  config = lib.mkMerge [
    {
      desk.listeners = lib.unique (lib.mapAttrsToList (_: d: d.listener) inbound);
    }
    (lib.mkIf (cfg != {}) {
      # Wire desk daemon listeners into the reusable firewall module; these only
      # take effect when the host enables `windot.firewall.enable`.
      windot.firewall = {
        allowPrograms = lib.mapAttrs (_: d: {program = lib.mkDefault d.listener;}) inbound;
        promptBlockPrograms = config.desk.listeners;
      };

      win.activationScripts.deskTasks = {
        deps = ["dsc"];
        text = ''
          Write-Host "nix-win: registering desk daemon scheduled tasks..." -ForegroundColor Cyan
          ${lib.concatStrings (lib.mapAttrsToList registerTaskScript cfg)}
        '';
      };

      # Restart so a new binary or config takes over without logging out.
      # Stopping a task does not always reach the daemon it started.
      win.activationScripts.serviceReloads = {
        deps = ["deskTasks"];
        text = lib.mkAfter ''
          Write-Host "nix-win: restarting desk daemons..." -ForegroundColor Cyan
          ${lib.concatStrings (lib.mapAttrsToList restartTaskScript cfg)}
        '';
      };
    })
  ];
}
