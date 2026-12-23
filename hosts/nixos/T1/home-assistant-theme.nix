# Pure-black AMOLED theme for Home Assistant on T1 (/var/lib/home-assistant/themes).
# Requires `frontend: themes: !include_dir_merge_named themes` in Home Assistant's
# configuration.yaml, then select "AMOLED Black" under Profile -> Theme in the app.
{pkgs, ...}: let
  dir = "/var/lib/home-assistant";
  amoledTheme = pkgs.writeText "amoled-black.yaml" ''
    AMOLED Black:
      # True #000000 OLED surfaces with hairline card borders and untouched accent/entity colors.
      modes:
        dark:
          primary-background-color: "#000000"
          secondary-background-color: "#000000"
          card-background-color: "#000000"
          ha-card-background: "#000000"
          ha-card-border-color: "#1F1F1F"
          ha-card-border-width: "1px"
          ha-card-box-shadow: "none"
          app-header-background-color: "#000000"
          sidebar-background-color: "#000000"
          mdc-theme-surface: "#000000"
          mdc-dialog-surface-color: "#0A0A0A"
          popup-background-color: "#0A0A0A"
          dialog-backdrop-filter: "blur(6px)"
          divider-color: "#1A1A1A"
          input-fill-color: "#0D0D0D"
          input-hover-line-color: "#333333"
          primary-text-color: "#E6E6E6"
          secondary-text-color: "#9E9E9E"
  '';
in {
  systemd.tmpfiles.rules = [
    "d ${dir}/themes 0755 root root -"
    "L+ ${dir}/themes/amoled-black.yaml - - - - ${amoledTheme}"
  ];
}
