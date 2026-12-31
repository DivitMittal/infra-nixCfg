## Vicinae launcher on every Windows host: scoop install, shared settings,
## and vicinae-server autostart at login.
##
## Config layout (%LOCALAPPDATA%\vicinae\config):
##   nix.json      Nix-owned settings from common/shared/vicinae.nix (shared with HM).
##   settings.json Bootstrapped/merged via activation script (not win.files) so
##                 GUI tweaks written by Vicinae are never clobbered on switch.
##                 Ensures "nix.json" is in .imports; Vicinae resolves relative
##                 imports against the importing file's directory
##                 (Manager::resolvePath in src/server/src/config/config.cpp),
##                 so user keys in settings.json still override nix.json.
## Why not VICINAE_OVERRIDES: it is split on ':' which mangles Windows drive
## paths (C:\...).
{config, ...}: let
  home = config.win.user.homeDirectory;
in {
  win.scoop.packages.vicinae.bucket = "extras";

  # Under "home", not "appdata-local": nix-win copies the files tree into the
  # toplevel before win.packages, read-only, and that second copy then fails
  # silently on any root both trees share (which would drop win.packages like
  # lan-mouse and uniclipboard under appdata-local).
  win.files."AppData/Local/vicinae/config/nix.json".text = builtins.toJSON config.shared.vicinae.settings;

  win.activationScripts.vicinaeSettings = {
    deps = ["files"];
    text = ''
      Write-Host "nix-win: ensuring Vicinae settings.json imports nix.json..." -ForegroundColor Cyan
      $vicinaeConfigDir = Join-Path $env:LOCALAPPDATA "vicinae\config"
      $vicinaeSettingsPath = Join-Path $vicinaeConfigDir "settings.json"
      if (-not (Test-Path -LiteralPath $vicinaeConfigDir)) {
          New-Item -ItemType Directory -Path $vicinaeConfigDir -Force | Out-Null
      }
      if (-not (Test-Path -LiteralPath $vicinaeSettingsPath)) {
          '{"imports":["nix.json"]}' | Set-Content -LiteralPath $vicinaeSettingsPath -Encoding utf8NoBOM
      } else {
          $vicinaeRaw = Get-Content -LiteralPath $vicinaeSettingsPath -Raw
          if ([string]::IsNullOrWhiteSpace($vicinaeRaw)) {
              '{"imports":["nix.json"]}' | Set-Content -LiteralPath $vicinaeSettingsPath -Encoding utf8NoBOM
          } else {
              $vicinaeData = $vicinaeRaw | ConvertFrom-Json -AsHashtable
              if ($null -eq $vicinaeData -or $vicinaeData -isnot [System.Collections.IDictionary]) {
                  $vicinaeData = [ordered]@{}
              }
              $vicinaeImports = @()
              if ($vicinaeData.ContainsKey('imports') -and $null -ne $vicinaeData['imports']) {
                  $vicinaeImports = @($vicinaeData['imports'])
              }
              if ($vicinaeImports -cnotcontains 'nix.json') {
                  $vicinaeData['imports'] = @('nix.json') + $vicinaeImports
                  ($vicinaeData | ConvertTo-Json -Depth 100) | Set-Content -LiteralPath $vicinaeSettingsPath -Encoding utf8NoBOM
              }
          }
      }
    '';
  };

  # HKCU Run key, so no elevation needed. Points at the scoop "current"
  # junction so upgrades do not break it.
  win.dsc.resource."Microsoft.Windows/Registry"."Vicinae Autostart" = {
    keyPath = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run";
    valueName = "Vicinae";
    valueData.String = "\"${home}\\scoop\\apps\\vicinae\\current\\bin\\vicinae-server.exe\"";
  };
}
