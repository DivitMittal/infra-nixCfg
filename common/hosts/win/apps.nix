## WezTerm and Firefox config shared by the Windows boot slots.
##
## Binaries stay Scoop packages (common/hosts/win/packages.nix). nix-win only
## places files. The Lua and the Firefox profile come from the same flakes
## Darwin and NixOS already import, so L1's old Catppuccin copies are not a
## second source.
##
## term-nixCfg and firefox-nixCfg are still home-manager modules. Windows
## consumes their files, not programs.wezterm / programs.firefox. The Firefox
## package below is the local checkout's profile build, because the published
## flake has no such output yet. Once that output is on github:DivitMittal/
## firefox-nixCfg, drop the path override.
{
  config,
  lib,
  pkgs,
  inputs,
  base16Scheme,
  ...
}: let
  cfg = config.windot;
  hex = name: "#${base16Scheme.${name}}";
  weztermSrc = inputs.term-nixCfg + "/config/home/gui/emulators/wezterm";
  weztermFiles = ["binds.lua" "options.lua" "smartSplits.lua" "tabline.lua" "wezterm.lua"];

  # Same TOML term-nixCfg's wezterm.nix renders into colors/cyberpunk.toml.
  cyberpunkToml = ''
    [colors]
    foreground      = "${hex "base05"}"
    background      = "${hex "base00"}"
    cursor_bg       = "${hex "base0C"}"
    cursor_fg       = "${hex "base00"}"
    cursor_border   = "${hex "base0C"}"
    selection_fg    = "${hex "base05"}"
    selection_bg    = "${hex "base02"}"
    scrollbar_thumb = "${hex "base02"}"
    split           = "${hex "base03"}"

    ansi = [
      "${hex "base00"}",
      "${hex "base08"}",
      "${hex "base0B"}",
      "${hex "base0A"}",
      "${hex "base0D"}",
      "${hex "base0E"}",
      "${hex "base0C"}",
      "${hex "base05"}",
    ]
    brights = [
      "${hex "base03"}",
      "${hex "base08"}",
      "${hex "base0B"}",
      "${hex "base09"}",
      "${hex "base0D"}",
      "${hex "base0F"}",
      "${hex "base0C"}",
      "${hex "base07"}",
    ]

    [colors.tab_bar]
    background          = "${hex "base00"}"
    inactive_tab_edge   = "${hex "base02"}"

    [colors.tab_bar.active_tab]
    bg_color = "${hex "base02"}"
    fg_color = "${hex "base0C"}"

    [colors.tab_bar.inactive_tab]
    bg_color = "${hex "base01"}"
    fg_color = "${hex "base04"}"

    [colors.tab_bar.inactive_tab_hover]
    bg_color = "${hex "base02"}"
    fg_color = "${hex "base05"}"
    italic   = true

    [colors.tab_bar.new_tab]
    bg_color = "${hex "base01"}"
    fg_color = "${hex "base0C"}"
  '';

  firefoxProfile = inputs.firefox-nixCfg.packages.${pkgs.stdenv.hostPlatform.system}.firefox-profile;
  managedFiles = [
    "user.js"
    "chrome/userChrome.css"
    "chrome/userContent.css"
  ];
in {
  options.windot = {
    featureWezterm = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Deploy term-nixCfg's WezTerm files for the Scoop binary.";
    };
    featureFirefox = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Deploy the firefox-nixCfg profile onto the Scoop Firefox profile.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.featureWezterm {
      win.files =
        (lib.listToAttrs (map (file: {
            name = ".config/wezterm/${file}";
            value = {source = weztermSrc + "/${file}";};
          })
          weztermFiles))
        // {
          ".config/wezterm/colors/cyberpunk.toml".text = cyberpunkToml;
        };
    })

    (lib.mkIf cfg.featureFirefox {
      # win.files copies out of the WSL store onto the Windows profile. The
      # activation step then installs only the declarative files into Scoop's
      # persisted profile, leaving places.sqlite and logins.json alone.
      # Autoconfig user scripts need config.js inside firefox.exe, which Scoop
      # cannot get, so chrome/ is still deployed but does not run on Windows.
      win.files =
        lib.listToAttrs (map (relPath: {
            name = ".local/share/nix-win/firefox-profile/${relPath}";
            value = {
              source = firefoxProfile + "/profile/${relPath}";
              # user.js is generated text. Keep LF so the store path is stable.
              lineEnding = "lf";
            };
          })
          managedFiles);

      win.activationScripts.firefoxProfile = {
        deps = ["files" "scoop"];
        text = ''
          Write-Host "nix-win: deploying Firefox profile..." -ForegroundColor Cyan
          $src = Join-Path $env:USERPROFILE ".local\share\nix-win\firefox-profile"
          $dst = Join-Path $env:USERPROFILE "scoop\persist\firefox\profile"
          if (-not (Test-Path (Join-Path $src "user.js"))) {
            Write-Warning "Staged Firefox user.js is missing ($src). Skipping."
            return
          }
          New-Item -ItemType Directory -Force -Path $dst | Out-Null
          Copy-Item -Path (Join-Path $src "user.js") -Destination (Join-Path $dst "user.js") -Force
          $chromeSrc = Join-Path $src "chrome"
          if (Test-Path $chromeSrc) {
            $chromeDst = Join-Path $dst "chrome"
            New-Item -ItemType Directory -Force -Path $chromeDst | Out-Null
            Copy-Item -Path (Join-Path $chromeSrc "*") -Destination $chromeDst -Force
          }
        '';
      };
    })
  ];
}
