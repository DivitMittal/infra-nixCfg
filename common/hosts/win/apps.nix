## Shared WezTerm configuration for the Scoop package on both Windows hosts.
{
  config,
  lib,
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
in {
  options.windot.featureWezterm = lib.mkEnableOption "shared WezTerm files for the Scoop binary" // {default = true;};

  config = lib.mkIf cfg.featureWezterm {
    win.files =
      (lib.listToAttrs (map (file: {
          name = ".config/wezterm/${file}";
          value = {source = weztermSrc + "/${file}";};
        })
        weztermFiles))
      // {
        ".config/wezterm/colors/cyberpunk.toml".text = cyberpunkToml;
      };
  };
}
