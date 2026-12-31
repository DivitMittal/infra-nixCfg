# Pure-black AMOLED theme for Home Assistant on T1, mounted at /config/themes.
# home-assistant.nix loads that directory. Select "AMOLED Black" under
# Profile -> Theme in the app.
{pkgs, ...}: let
  themes = pkgs.writeTextDir "amoled-black.yaml" ''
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
  # A symlink into /nix/store would dangle inside the container.
  virtualisation.oci-containers.containers.home-assistant.volumes = ["${themes}:/config/themes:ro"];
}
