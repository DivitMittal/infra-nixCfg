## Dotfiles shared across Windows hosts.
## Ported from playbooks-4-windows' home/common/*.j2 and roles/dotfiles/tasks/configs.yml.
##
## Git and Starship configs are shared with Home Manager via common/shared/{git,starship}.nix.
## Per-host feature toggles live under `windot.*`, set by each hosts/win/<hostName>/main.nix.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.windot;
  home = config.win.user.homeDirectory;
  configHome = "${home}\\.config";
  gitSettings = lib.recursiveUpdate config.shared.git.settings (
    {
      core = {
        editor = "nvim";
        excludesfile = "~/.config/git/ignore";
      };
      credential.selected = "manager";
      status.showUntrackedFiles = "no";
      safe.directory = "*";
    }
    // lib.optionalAttrs (cfg.gitSigningKey != null) {
      user.signingkey = cfg.gitSigningKey;
      commit.gpgsign = true;
    }
  );
  starshipSettings = lib.recursiveUpdate config.shared.starship.settings {
    # POSIX `test -n "$YAZI_LEVEL"` doesn't run cleanly under pwsh.
    custom.yazi.disabled = true;
    battery.disabled = !cfg.isLaptop;
  };
in {
  options.windot = {
    gitSigningKey = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "git user.signingkey — null disables commit signing.";
    };
    isLaptop = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to show the Starship battery module.";
    };
    featureMsys2 = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };
    featureStarship = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };
  };

  config = {
    win.files = {
      # ── Git (from common/shared/git.nix) ──────────────────────────────────
      ".config/git/config".text =
        "# Managed by nix-win — do not edit by hand.\n"
        + lib.generators.toGitINI gitSettings;

      ".config/git/attributes".text = lib.concatLines config.shared.git.attributes;
      ".config/git/ignore".text = lib.concatLines config.shared.git.ignores;

      "Documents/powershell.config.json".text = builtins.toJSON {
        "Microsoft.PowerShell:ExecutionPolicy" = "RemoteSigned";
      };

      # ── Starship prompt (from common/shared/starship.nix) ─────────────────
      ".config/starship.toml" = lib.mkIf cfg.featureStarship {
        source = (pkgs.formats.toml {}).generate "starship.toml" starshipSettings;
      };
    };

    # ── PowerShell profile ─────────────────────────────────────────────────
    # Uses nix-win's dedicated module, which writes to the path pwsh 7
    # actually auto-loads (Documents/PowerShell/Microsoft.PowerShell_profile.ps1).
    # The Ansible version wrote to Documents/PowerShell/Profile.ps1, which pwsh
    # does not auto-source — this is a fix, not just a port.
    win.powershell.profile = ''
      # Managed by nix-win — do not edit by hand.

      # ── Environment Variables ──────────────────────────────────────────────
      # Duplicates the Machine-scope values from ../settings.nix so this shell
      # sees them immediately, without waiting for a new logon/process.
      $env:EDITOR         = "vim"
      $env:VISUAL         = "vim"
      $env:SHELL          = "pwsh"
      $env:XDG_CONFIG_HOME = "${configHome}"
      $env:XDG_DATA_HOME   = "${home}\.local\share"
      $env:XDG_CACHE_HOME  = "${home}\.cache"
      $env:STARSHIP_CONFIG = "${configHome}\starship.toml"
      $env:GIT_CONFIG_GLOBAL = "${configHome}\git\config"

      # ── Aliases — Package Management ───────────────────────────────────────
      function scoop-ultimate {
          Write-Host "[scoop] Updating Scoop..." -ForegroundColor Cyan
          scoop update
          Write-Host "[scoop] Updating all packages..." -ForegroundColor Cyan
          scoop update --all
          Write-Host "[scoop] Cleaning old versions..." -ForegroundColor Cyan
          scoop cleanup --all
          Write-Host "[scoop] Clearing cache..." -ForegroundColor Cyan
          scoop cache rm *
          Write-Host "[scoop] Done." -ForegroundColor Green
      }

      function winget-ultimate {
          Write-Host "[winget] Updating sources..." -ForegroundColor Cyan
          winget source update
          Write-Host "[winget] Upgrading all packages..." -ForegroundColor Cyan
          winget upgrade --all --accept-source-agreements --accept-package-agreements --silent
          Write-Host "[winget] Done." -ForegroundColor Green
      }

      function store-ultimate {
          Write-Host "[store] Applying Microsoft Store updates..." -ForegroundColor Cyan
          store updates --apply
          Write-Host "[store] Done." -ForegroundColor Green
      }

      function windows-ultimate {
          scoop-ultimate
          winget-ultimate
          store-ultimate
          windows-backup
      }

      function windows-backup {
          $backupDir = "${home}\.local\state\windows-backup"
          if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory $backupDir | Out-Null }
          Write-Host "[backup] Saving Scoop list..." -ForegroundColor Cyan
          scoop list > "$backupDir\scoop_backup.txt"
          Write-Host "[backup] Saving Winget list..." -ForegroundColor Cyan
          winget list > "$backupDir\winget_backup.txt"
          Write-Host "[backup] Saved to $backupDir" -ForegroundColor Green
      }

      ${lib.optionalString cfg.featureMsys2 ''
        # ── MSYS2 ─────────────────────────────────────────────────────────────
        function msys {
            & "${home}\scoop\apps\msys2\current\msys2_shell.cmd" -shell fish @args
        }
      ''}

      # ── Shell Initialisation ────────────────────────────────────────────────
      if (Get-Command fastfetch -ErrorAction SilentlyContinue) {
          fastfetch
      }

      ${lib.optionalString cfg.featureStarship ''
        if (Get-Command starship -ErrorAction SilentlyContinue) {
            Invoke-Expression (&starship init powershell)
        }
      ''}
    '';
  };
}
