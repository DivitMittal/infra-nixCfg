{pkgs, ...}: let
  palette = import ../../../lib/palette.nix {inherit pkgs;};
  c = n: "#${palette.base16Scheme.${n}}";
in {
  ## Termux settings
  android-integration = {
    am.enable = true;
    termux-open.enable = true;
    termux-open-url.enable = true;
    termux-reload-settings.enable = true;
    termux-setup-storage.enable = true;
  };
  # ~/.termux/colors.properties and font.ttf: the files Termux:Styling (TLNix:Styling
  # on launcher hosts) writes, so they are owned here instead of picked in the app.
  # Same base16 palette as stylix everywhere else, mapped to ANSI the stylix way.
  terminal = {
    colors = {
      background = c "base00";
      foreground = c "base05";
      cursor = c "base0C";
      color0 = c "base00";
      color1 = c "base08";
      color2 = c "base0B";
      color3 = c "base0A";
      color4 = c "base0D";
      color5 = c "base0E";
      color6 = c "base0C";
      color7 = c "base05";
      color8 = c "base03";
      color9 = c "base08";
      color10 = c "base0B";
      color11 = c "base0A";
      color12 = c "base0D";
      color13 = c "base0E";
      color14 = c "base0C";
      color15 = c "base07";
    };
    font = "${palette.fonts.monospace.package}/share/fonts/truetype/NerdFonts/CaskaydiaCove/CaskaydiaCoveNerdFontMono-Regular.ttf";
  };
}
