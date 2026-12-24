## Windows registry/explorer/environment/PATH settings shared across hosts.
## Ported from playbooks-4-windows' roles/windows_settings/tasks/{registry,explorer,environment,path}.yml.
##
## IMPORTANT — elevation: entries under HKLM (developer mode, telemetry,
## activity feed) require `nix-win switch` to run from an elevated
## (Administrator) PowerShell/WSL session. HKCU-only entries (including
## HKCU\Environment user env vars) do not.
##
## User environment variables are declared once under `windot.env`, written to
## HKCU\Environment via native DSC v3 `Microsoft.Windows/Registry` resources
## (no WinRM / Windows PowerShell 5.1 PSDSC), announced to Explorer/new
## processes via WM_SETTINGCHANGE, and mirrored into `win.powershell.profile`
## by ./dotfiles.nix.
{
  config,
  lib,
  ...
}: let
  cfg = config.windot;
  home = config.win.user.homeDirectory;
  configHome = "${home}\\.config";

  mkAdvanced = valueName: dword: {
    keyPath = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced";
    inherit valueName;
    valueData.DWord = dword;
  };

  mkEnvReg = name: value: {
    keyPath = "HKCU\\Environment";
    valueName = name;
    valueData =
      if builtins.match ".*%[^%]+%.*" value != null
      then {ExpandString = value;}
      else {
        String =
          if value == ""
          then "[concat('', '')]"
          else value;
      };
  };
in {
  options.windot = {
    editor = lib.mkOption {
      type = lib.types.str;
      default = "nvim";
      description = "Default editor command for EDITOR, VISUAL, and git core.editor.";
    };

    env = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      description = ''
        User-scope environment variables written to HKCU\Environment via native
        DSC Registry resources and exported in the PowerShell profile.
      '';
    };
  };

  config = {
    windot.env = lib.mapAttrs (_: lib.mkDefault) {
      EDITOR = cfg.editor;
      VISUAL = cfg.editor;
      SHELL = "pwsh";
      XDG_CONFIG_HOME = configHome;
      XDG_DATA_HOME = "${home}\\.local\\share";
      XDG_CACHE_HOME = "${home}\\.cache";
      XDG_STATE_HOME = "${home}\\.local\\state";
      STARSHIP_CONFIG = "${configHome}\\starship.toml";
      GIT_CONFIG_GLOBAL = "${configHome}\\git\\config";
    };

    win.dsc.enable = true;

    # keyPath takes the hive without a colon (HKLM\..., not PowerShell's HKLM:\...);
    # the colon form fails the whole DSC run with "Invalid hive".
    win.dsc.resource."Microsoft.Windows/Registry" =
      {
        # ── Developer Mode — symlinks without UAC prompt (HKLM, needs admin) ──
        "Developer Mode".keyPath = "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\AppModelUnlock";
        "Developer Mode".valueName = "AllowDevelopmentWithoutDevLicense";
        "Developer Mode".valueData.DWord = 1;

        # ── Telemetry / Privacy (HKLM entries need admin) ──────────────────────
        "Telemetry Level".keyPath = "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\DataCollection";
        "Telemetry Level".valueName = "AllowTelemetry";
        "Telemetry Level".valueData.DWord = 1; # 0=Off 1=Basic 2=Enhanced 3=Full

        "Advertising ID".keyPath = "HKCU\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\AdvertisingInfo";
        "Advertising ID".valueName = "Enabled";
        "Advertising ID".valueData.DWord = 0; # disabled

        "Activity Feed".keyPath = "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\System";
        "Activity Feed".valueName = "EnableActivityFeed";
        "Activity Feed".valueData.DWord = 0; # disabled

        # ── Context Menu — restore full Windows 11 right-click menu ───────────
        "Full Context Menu".keyPath = "HKCU\\Software\\Classes\\CLSID\\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\\InprocServer32";
        # An expression, not "": DSC 3.2 fails the whole run on a literal empty
        # string ("Unable to parse statement root"), and the menu needs the default
        # value set to empty rather than absent.
        "Full Context Menu".valueData.String = "[concat('', '')]";

        # ── Taskbar ─────────────────────────────────────────────────────────────
        "Taskbar Combine" = mkAdvanced "TaskbarGlomLevel" 0; # 0=always 1=when full 2=never
        "Taskbar Search".keyPath = "HKCU\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Search";
        "Taskbar Search".valueName = "SearchboxTaskbarMode";
        "Taskbar Search".valueData.DWord = 0;

        # ── AutoRun hardening — remove CMD AutoRun entirely ────────────────────
        "CMD AutoRun"._exist = false;
        "CMD AutoRun".keyPath = "HKCU\\SOFTWARE\\Microsoft\\Command Processor";
        "CMD AutoRun".valueName = "AutoRun";

        # ── File Associations ───────────────────────────────────────────────────
        ".toml -> vim".keyPath = "HKCU\\SOFTWARE\\Classes\\.toml";
        ".toml -> vim".valueData.String = "toml_auto_file";

        # ── Explorer preferences (roles/windows_settings/tasks/explorer.yml) ───
        "Explorer: show extensions" = mkAdvanced "HideFileExt" 0;
        "Explorer: show hidden" = mkAdvanced "Hidden" 1;
        "Explorer: show protected OS files" = mkAdvanced "ShowSuperHidden" 0;
        "Explorer: expand to current folder" = mkAdvanced "NavPaneExpandToCurrentFolder" 1;
        "Explorer: launch to This PC" = mkAdvanced "LaunchTo" 1; # 1=This PC 2=Quick Access
        "Explorer: full path in title bar" = mkAdvanced "FullPath" 1;
        "Explorer: full path in address bar" = mkAdvanced "FullPathAddress" 1;
        "Explorer: disable shake to minimise" = mkAdvanced "DisallowShaking" 1;
      }
      # ── User-scoped env vars (HKCU\Environment via native Registry DSC) ───
      // lib.mapAttrs' (name: value: lib.nameValuePair "Env: ${name}" (mkEnvReg name value)) cfg.env;

    # ── User PATH — order matters, first entry wins (roles/windows_settings/tasks/path.yml) ──
    win.environment.userPath =
      [
        "${home}\\.local\\bin"
        "${home}\\scoop\\shims"
      ]
      ++ lib.optional cfg.featureMsys2 "${home}\\scoop\\apps\\msys2\\current\\mingw64\\bin";

    # Notify Explorer and newly launched processes of HKCU\Environment updates
    # written by DSC without requiring a relogon.
    win.activationScripts.envBroadcast = lib.mkIf (cfg.env != {}) {
      deps = ["dsc"];
      text = ''
        Write-Host "nix-win: broadcasting WM_SETTINGCHANGE for Environment..." -ForegroundColor Cyan
        if (-not ('WinDot.EnvBroadcast' -as [type])) {
            Add-Type -Namespace 'WinDot' -Name 'EnvBroadcast' -MemberDefinition '
                [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
                public static extern IntPtr SendMessageTimeout(
                    IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam,
                    uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
            '
        }
        [UIntPtr]$envBroadcastResult = [UIntPtr]::Zero
        [void][WinDot.EnvBroadcast]::SendMessageTimeout(
            [IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Environment',
            0x0002, 5000, [ref]$envBroadcastResult
        )
      '';
    };

    # ── Power plan — not a registry value, so it rides a dedicated activation
    # phase rather than the DSC resource list. Idempotent: powercfg is a no-op
    # if already active.
    win.activationScripts.powerPlan = {
      deps = ["dsc"];
      text = ''
        Write-Host "nix-win: applying power plan..." -ForegroundColor Cyan
        powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e
      '';
    };
  };
}
