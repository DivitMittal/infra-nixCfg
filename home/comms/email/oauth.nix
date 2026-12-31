{
  pkgs,
  config,
  lib,
  ...
}: let
  clientId = config.age.secrets."google/client_id.age".path;
  clientSecret = config.age.secrets."google/client_secret.age".path;
  posixInit = ''
    [ -r "${clientId}" ] && export GOOGLE_CLIENT_ID=$(< "${clientId}")
    [ -r "${clientSecret}" ] && export GOOGLE_CLIENT_SECRET=$(< "${clientSecret}")
  '';
  ## Wrap oauth2 so non-interactive / GUI / launchd callers inherit Google OAuth
  ## credentials from agenix without relying on shell init or PATH. Also guard
  ## against missing/minimal locale: rage 0.11.4 panics in locale_config on macOS
  ## when LC_ALL/LANG are unset (or LANG=C/C.UTF-8 without LC_ALL).
  wrappedOauth2 = pkgs.symlinkJoin {
    name = "mutt-oauth2-wrapped";
    paths = [pkgs.custom.mutt-oauth2];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/oauth2 \
        --run 'if [ -z "''${LC_ALL:-}" ] && { [ -z "''${LANG:-}" ] || [ "''${LANG:-}" = "C" ] || [ "''${LANG:-}" = "C.UTF-8" ]; }; then export LC_ALL=C.UTF-8; fi' \
        --run 'if [ -z "''${GOOGLE_CLIENT_ID:-}" ] && [ -r "${clientId}" ]; then GOOGLE_CLIENT_ID="$(< "${clientId}")"; export GOOGLE_CLIENT_ID; fi' \
        --run 'if [ -z "''${GOOGLE_CLIENT_SECRET:-}" ] && [ -r "${clientSecret}" ]; then GOOGLE_CLIENT_SECRET="$(< "${clientSecret}")"; export GOOGLE_CLIENT_SECRET; fi'
    '';
    inherit (pkgs.custom.mutt-oauth2) meta;
  };
in {
  options.infra.oauth2.package = lib.mkOption {
    type = lib.types.package;
    default = wrappedOauth2;
    description = "Wrapped mutt-oauth2 executable that loads Google OAuth credentials from agenix when unset.";
  };

  config = {
    # Expose Google OAuth credentials as env vars by reading decrypted age files at shell startup.
    # pkgs/custom/mutt-oauth2 reads these at runtime for the Google registration,
    # keeping manual interactive tools compatible with the wrapped binary above.
    programs = {
      fish.shellInit = lib.mkIf config.programs.fish.enable ''
        if test -r "${clientId}"
          set -gx GOOGLE_CLIENT_ID (cat "${clientId}")
        end
        if test -r "${clientSecret}"
          set -gx GOOGLE_CLIENT_SECRET (cat "${clientSecret}")
        end
      '';
      bash.initExtra = lib.mkIf config.programs.bash.enable posixInit;
      zsh.initContent = lib.mkIf config.programs.zsh.enable posixInit;
    };

    home.packages = [
      # Usage (one-time per account):
      #   oauth2 ~/.local/share/oauth2/<email> --authorize
      #   Microsoft: registration → microsoft | flow → localhostauthcode or devicecode
      #   Google:    registration → google    | flow → localhostauthcode
      config.infra.oauth2.package
    ];
  };
}
