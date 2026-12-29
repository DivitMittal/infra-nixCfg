## Rex Desktop for Windows (preview channel) on every Windows host.
##
## Upstream (`https://blob.superlogical.com/download/rex-win32/preview/latest.exe`)
## redirects to a versioned immutable binary on `dl.superlogical.com` indexed by
## its Sparkle `appcast.xml` and tracked in `pkgs/nvfetcher.toml` as
## `rex-windows-x86_64`.
##
## `Rex-<ver>-x64.exe` is a standalone native PE32+ executable (`rexapp.exe` in
## its own `--help` usage), not an NSIS/Inno/Squirrel/Velopack installer wrapper,
## and exposes no silent install CLI flag (`--install` opens a GUI setup wizard).
## Installing it directly through `win.packages.rex-desktop` places
## `%LOCALAPPDATA%\rex-desktop\bin\rexapp.exe` on user `PATH` (without shadowing
## L2's `rex` WSL CLI shim), and an idempotent activation script maintains its
## Start Menu shortcut (`Rex.lnk`).
{
  self,
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.windot.rexDesktop;

  source = (pkgs.callPackage (self + "/pkgs/_sources/generated.nix") {}).rex-windows-x86_64;
  package = pkgs.runCommand "rex-desktop-windows-${source.version}" {} ''
    mkdir -p $out/bin
    cp ${source.src} $out/bin/rexapp.exe
  '';
in {
  options.windot.rexDesktop = {
    enable =
      mkEnableOption "Rex Desktop for Windows"
      // {
        default = true;
      };
  };

  config = mkIf cfg.enable {
    # Lands in %LOCALAPPDATA%\rex-desktop\bin\rexapp.exe, added to user PATH.
    win.packages.rex-desktop.package = package;

    win.activationScripts.rexDesktopShortcut = {
      deps = ["files"];
      text = ''
        Write-Host "nix-win: ensuring Rex Desktop Start Menu shortcut..." -ForegroundColor Cyan
        $rexExe = Join-Path $env:LOCALAPPDATA "rex-desktop\bin\rexapp.exe"
        $rexShortcutDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
        $rexShortcutPath = Join-Path $rexShortcutDir "Rex.lnk"
        if (-not (Test-Path -LiteralPath $rexShortcutDir)) {
            New-Item -ItemType Directory -Path $rexShortcutDir -Force | Out-Null
        }
        $rexShell = New-Object -ComObject WScript.Shell
        $rexNeedsUpdate = $true
        if (Test-Path -LiteralPath $rexShortcutPath) {
            $rexExisting = $rexShell.CreateShortcut($rexShortcutPath)
            if ($rexExisting.TargetPath -eq $rexExe -and $rexExisting.IconLocation -eq "$rexExe,0") {
                $rexNeedsUpdate = $false
            }
        }
        if ($rexNeedsUpdate) {
            $rexShortcut = $rexShell.CreateShortcut($rexShortcutPath)
            $rexShortcut.TargetPath = $rexExe
            $rexShortcut.WorkingDirectory = $env:USERPROFILE
            $rexShortcut.IconLocation = "$rexExe,0"
            $rexShortcut.Description = "Rex Desktop"
            $rexShortcut.Save()
        }
      '';
    };
  };
}
