## OpenSSH on L2's Windows boot.
##
## The listener is the Scoop sshd that is already running (not the Windows
## capability). Its binary path stays untouched: nix-win deploys over this
## session, and pointing the service at another sshd.exe would restart it.
## Password and keyboard-interactive logins are turned off, matching the other
## homelab hosts. vanee is an administrator, so the key that sshd actually reads
## is ProgramData\ssh\administrators_authorized_keys.
_: {
  win.scoop.packages.openssh.bucket = "main";

  win.dsc.psdsc.service.sshd = {
    Ensure = "Present";
    StartupType = "Automatic";
    State = "Running";
    BuiltInAccount = "LocalSystem";
  };

  # Same public key as hosts/darwin/L1/services/ssh.nix.
  win.files."ssh/administrators_authorized_keys" = {
    targetRoot = "programdata";
    lineEnding = "crlf";
    text = ''
      ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHiaeSJP9C/rfe4nldhwrXjCJ3qP4qTWreR4lHMr/1BI homelab-agenix
    '';
  };

  # The key file is ignored unless only Administrators and SYSTEM can read it.
  # sshd reloads sshd_config per connection, so correcting it does not restart
  # the service.
  win.activationScripts.sshd = {
    deps = ["dsc"];
    text = ''
      Write-Host "nix-win: locking down OpenSSH..." -ForegroundColor Cyan
      $cfg = 'C:\ProgramData\ssh\sshd_config'
      if (-not (Test-Path -LiteralPath $cfg)) { throw "nix-win: $cfg is missing" }
      $text = [IO.File]::ReadAllText($cfg)
      function Set-Directive([string] $text, [string] $name, [string] $value) {
        $pattern = '(?m)^#?\s*' + [regex]::Escape($name) + '\s+.*$'
        $line = "$name $value"
        if ($text -match $pattern) { return [regex]::Replace($text, $pattern, $line) }
        return $text.TrimEnd() + "`r`n$line`r`n"
      }
      $updated = Set-Directive $text 'PasswordAuthentication' 'no'
      $updated = Set-Directive $updated 'KbdInteractiveAuthentication' 'no'
      if ($updated -ne $text) { [IO.File]::WriteAllText($cfg, $updated) }
      icacls 'C:\ProgramData\ssh\administrators_authorized_keys' /inheritance:r /grant:r Administrators:F /grant:r SYSTEM:F | Out-Null
      if ($LASTEXITCODE -ne 0) { throw "nix-win: fixing the OpenSSH administrators key ACL failed ($LASTEXITCODE)" }
    '';
  };
}
