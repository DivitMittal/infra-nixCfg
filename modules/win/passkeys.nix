## Reusable Windows passkey provider, the counterpart of KeeForge (macOS),
## PassKeeZ (Linux) and Keepass2Android (Android).
##
## KeePassPasskey answers Windows 11's native WebAuthn plugin API, so no browser
## extension is involved. It signs inside KeePass with the entries of the
## Syncthing-shared %USERPROFILE%\Sync\passkeys.kdbx, in KeePassXC's
## KPEX_PASSKEY_* format.
##
## Manual, once per user: Windows Hello must be set up, and KeePassPasskey must
## be switched on in Settings > Accounts > Passkeys > Advanced options.
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.windot.passkeys;
  home = config.win.user.homeDirectory;
  scoopApp = name: "${home}\\scoop\\apps\\${name}\\current";
in {
  options.windot.passkeys = {
    enable = mkEnableOption "KeePass-backed Windows passkey provider";

    database = mkOption {
      type = types.str;
      default = "${home}\\Sync\\passkeys.kdbx";
      description = "KDBX database KeePass opens at login to serve passkeys.";
    };
  };

  config = mkIf cfg.enable {
    win.scoop.packages = {
      keepass.bucket = "extras";
      syncthing.bucket = "main";
    };

    # KeePassPasskey. The GitHub build needs its certificate trusted
    # machine-wide; the Store build does not, and it updates itself.
    win.winget.packages."9NWNFHJPSPGZ".source = "msstore";

    # Keeps the database in sync with the other devices. Pairing is done once in
    # Syncthing itself; the ignore file limits this machine to the database.
    win.files."Sync/.stignore".text = ''
      !/passkeys.kdbx
      *
    '';
    desk.daemons.Syncthing = {
      executable = "${scoopApp "syncthing"}\\syncthing.exe";
      arguments = "serve --no-browser";
      log = "${home}\\AppData\\Local\\Syncthing\\daemon.log";
      processes = ["syncthing"];
    };

    # Take the plugin from the installed app, so the two versions match.
    win.activationScripts.keepassPasskeyPlugin = {
      deps = ["winget"];
      text = ''
        Write-Host "nix-win: installing the KeePassPasskey plugin into KeePass..." -ForegroundColor Cyan
        $passkeyApp = Get-AppxPackage -Name '*KeePassPasskey*' | Select-Object -First 1
        $passkeyPlugins = '${scoopApp "keepass"}\Plugins'
        if (-not $passkeyApp) {
            Write-Warning 'nix-win: KeePassPasskey is not installed; skipping its KeePass plugin'
        } elseif (-not (Test-Path -LiteralPath $passkeyPlugins)) {
            Write-Warning "nix-win: $passkeyPlugins is missing; skipping the KeePassPasskey plugin"
        } else {
            $passkeySource = Join-Path $passkeyApp.InstallLocation 'KeePassPasskeyPlugin\KeePassPasskey.dll'
            $passkeyTarget = Join-Path $passkeyPlugins 'KeePassPasskey.dll'
            $passkeyCurrent = (Test-Path -LiteralPath $passkeyTarget) -and
                (Get-FileHash -LiteralPath $passkeySource).Hash -eq (Get-FileHash -LiteralPath $passkeyTarget).Hash
            if (-not $passkeyCurrent) {
                try {
                    Copy-Item -LiteralPath $passkeySource -Destination $passkeyTarget -Force -ErrorAction Stop
                } catch {
                    # KeePass keeps the DLL open. Never close it: it may hold unsaved changes.
                    Write-Warning "nix-win: could not update the KeePassPasskey plugin, close KeePass and redeploy: $_"
                }
            }
        }
      '';
    };

    # The provider needs KeePass running.
    win.dsc.resource."Microsoft.Windows/Registry"."KeePass Autostart" = {
      keyPath = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run";
      valueName = "KeePass";
      valueData.String = "\"${scoopApp "keepass"}\\KeePass.exe\" \"${cfg.database}\" -minimize";
    };
  };
}
