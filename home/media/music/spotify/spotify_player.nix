{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}: {
  programs.spotify-player = {
    enable = true;
    # librespot streaming is refused by Spotify (audio key error 0 1), so on
    # darwin another client is the playback device:
    #   - aarch64-darwin: on-demand Spotify Soloist launchd agent (./soloist.nix)
    #   - x86_64-darwin: on-demand Soloist (via Wine Staging) is also available,
    #     but spotify/soloist#3 still caps streams at 160 kbps Vorbis; unless
    #     Soloist is already running, launch Spotify.app hidden first so playback
    #     keeps lossless and doesn't 404.
    package =
      if hostPlatform.isDarwin && hostPlatform.isx86_64
      then
        pkgs.symlinkJoin {
          name = "spotify-player-wrapped";
          paths = [pkgs.custom.spotify-player];
          nativeBuildInputs = [pkgs.makeWrapper];
          postBuild = ''
            rm $out/bin/spotify_player
            makeWrapper ${lib.getExe pkgs.custom.spotify-player} $out/bin/spotify_player \
              --run 'pgrep -xq Spotify || pgrep -fq "soloist\.exe" || { /usr/bin/open -gj -a Spotify; sleep 4; }'
          '';
          inherit (pkgs.custom.spotify-player) meta;
        }
      else if hostPlatform.isDarwin
      then pkgs.custom.spotify-player
      else pkgs.spotify-player;

    settings =
      lib.optionalAttrs hostPlatform.isDarwin {
        # Let the official Spotify app handle audio when Spotify refuses
        # the decryption keys required by the built-in librespot player.
        enable_streaming = "Never";
      }
      // {
        client_id = "561a7e0b6be94efc8f25374180fbe62a";
        login_redirect_uri = "http://127.0.0.1:8989/login";
        enable_media_control = true;
        enable_notify = false;
        enable_cover_image_cache = true;
        cover_img_width = 10;
        cover_img_length = 10;
        cover_img_scale = 2;
        playback_format = "          {status} {track} • {artists}\n          {album}\n          {metadata}";

        device = {
          name = config.hostSpec.hostName;
          device_type = "computer";
          volume = 100;
          bitrate = 320;
          audio_cache = true;
          normalization = false;
          autoplay = true;
        };
        layout = {
          playback_window_position = "Bottom";
        };
      };

    keymaps = [
      {
        command = "None";
        key_sequence = "q";
      }
    ];
  };
}
