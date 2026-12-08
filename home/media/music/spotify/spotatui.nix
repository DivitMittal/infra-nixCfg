{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}: let
  # spotatui's Soloist engine needs Spotify's Soloist binary, which exists for
  # Apple Silicon only. Elsewhere spotatui would fall back to librespot and
  # hit the "audio key error 0 1" block, so keep it off there.
  enable = hostPlatform.isDarwin && hostPlatform.isAarch64;
  soloist = config.services.soloist;

  # spotatui reads the Soloist key from SPOTATUI_SOLOIST_API_KEY; the agenix
  # secret holds the bare key, so export it per run instead of writing
  # soloist_credentials.yml to disk.
  spotatui = pkgs.writeShellScriptBin "spotatui" ''
    ${lib.optionalString (soloist.apiKeyFile != null) ''
      if [ -r ${lib.escapeShellArg soloist.apiKeyFile} ]; then
        SPOTATUI_SOLOIST_API_KEY="$(cat ${lib.escapeShellArg soloist.apiKeyFile})"
        export SPOTATUI_SOLOIST_API_KEY
      fi
    ''}
    exec ${lib.getExe pkgs.custom.spotatui-bin} "$@"
  '';
in {
  programs.spotatui = lib.mkIf enable {
    enable = true;
    package = spotatui;
    settings = {
      enable_global_song_count = false;
      behavior = {
        enable_discord_rpc = false;
        enable_announcements = false;
        # TUI only: spotatui runs its own Soloist child as its Connect device.
        enable_streaming = true;
        playback_engine = "soloist";
        soloist_path = lib.getExe soloist.package;
        soloist_audio_quality = "lossless";
      };
    };
  };
}
