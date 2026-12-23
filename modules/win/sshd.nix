## Reusable Windows OpenSSH server module.
## Manages administrators_authorized_keys, hardens sshd_config, fixes key file
## ACLs, and ensures the `sshd` service is Automatic and running via native
## PowerShell 7 cmdlets — without restarting an already-running `sshd` (since
## nix-win deploys over SSH).
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.windot.sshd;

  psSingleQuote = s: "'${lib.replaceStrings ["'"] ["''"] s}'";

  directives =
    lib.optionalAttrs cfg.disablePasswordAuth {
      PasswordAuthentication = "no";
      KbdInteractiveAuthentication = "no";
    }
    // cfg.extraDirectives;
in {
  options.windot.sshd = {
    enable = mkEnableOption "OpenSSH server configuration and lockdown";

    installScoopPackage = mkOption {
      type = types.bool;
      default = true;
      description = "Install the Scoop openssh package from the main bucket.";
    };

    authorizedKeys = mkOption {
      type = types.listOf types.str;
      default = [];
      description = ''
        SSH public keys written to C:\ProgramData\ssh\administrators_authorized_keys
        (used by Windows OpenSSH for Administrator accounts).
      '';
    };

    disablePasswordAuth = mkOption {
      type = types.bool;
      default = true;
      description = "Set PasswordAuthentication no and KbdInteractiveAuthentication no in sshd_config.";
    };

    extraDirectives = mkOption {
      type = types.attrsOf types.str;
      default = {};
      example = {
        PubkeyAuthentication = "yes";
      };
      description = "Additional sshd_config directives to set in C:\\ProgramData\\ssh\\sshd_config.";
    };
  };

  config = mkIf cfg.enable {
    win.scoop.packages.openssh = mkIf cfg.installScoopPackage {bucket = "main";};

    win.files."ssh/administrators_authorized_keys" = mkIf (cfg.authorizedKeys != []) {
      targetRoot = "programdata";
      lineEnding = "crlf";
      text = lib.concatStringsSep "\n" cfg.authorizedKeys + "\n";
    };

    # The key file is ignored unless only Administrators and SYSTEM can read it.
    # sshd reloads sshd_config per connection, so correcting it does not restart
    # the service.
    win.activationScripts.sshd = {
      deps = ["dsc"];
      text = ''
        Write-Host "nix-win: locking down OpenSSH..." -ForegroundColor Cyan
        $sshdCfgPath = 'C:\ProgramData\ssh\sshd_config'
        if (-not (Test-Path -LiteralPath $sshdCfgPath)) { throw "nix-win: $sshdCfgPath is missing" }
        ${lib.optionalString (directives != {}) ''
          $sshdCfgText = [IO.File]::ReadAllText($sshdCfgPath)
          function Set-SshdDirective([string] $text, [string] $name, [string] $value) {
              $pattern = '(?m)^#?\s*' + [regex]::Escape($name) + '\s+.*$'
              $line = "$name $value"
              if ($text -match $pattern) { return [regex]::Replace($text, $pattern, $line) }
              return $text.TrimEnd() + "`r`n$line`r`n"
          }
          $sshdCfgUpdated = $sshdCfgText
          ${lib.concatStrings (lib.mapAttrsToList (name: value: ''
              $sshdCfgUpdated = Set-SshdDirective $sshdCfgUpdated ${psSingleQuote name} ${psSingleQuote value}
            '')
            directives)}
          if ($sshdCfgUpdated -ne $sshdCfgText) { [IO.File]::WriteAllText($sshdCfgPath, $sshdCfgUpdated) }
        ''}${lib.optionalString (cfg.authorizedKeys != []) ''
          icacls 'C:\ProgramData\ssh\administrators_authorized_keys' /inheritance:r /grant:r Administrators:F /grant:r SYSTEM:F | Out-Null
          if ($LASTEXITCODE -ne 0) { throw "nix-win: fixing the OpenSSH administrators key ACL failed ($LASTEXITCODE)" }
        ''}
        Write-Host "nix-win: ensuring sshd service is Automatic and running..." -ForegroundColor Cyan
        $sshdService = Get-Service -Name 'sshd' -ErrorAction Stop
        if ($sshdService.StartType -ne 'Automatic') {
            Set-Service -Name 'sshd' -StartupType Automatic
        }
        # Only start when stopped: never restart an active sshd, since deploys
        # run over this SSH session and its binary path stays untouched.
        if ($sshdService.Status -ne 'Running') {
            Start-Service -Name 'sshd'
        }
      '';
    };

    win.activationScripts.postActivation.deps = ["sshd"];
  };
}
