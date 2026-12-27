{
  inputs,
  config,
  lib,
  hostPlatform,
  ...
}: let
  # Enable by default on Apple Silicon only. On x86_64-darwin, soloist-bin
  # runs the Windows build under Wine Staging, which works, but upstream
  # spotify/soloist#3 currently caps streams at 160 kbps Vorbis on all
  # platforms. Keep x86_64-darwin on Spotify.app for lossless until #3 is fixed.
  enable = hostPlatform.isDarwin && hostPlatform.isAarch64;
  secretFile = inputs.infra-nixCfg-secrets + "/secrets/media/soloist-api-key.age";
  # Lets hosts evaluate before the secret has been created.
  haveSecret = builtins.pathExists secretFile;
in
  lib.mkIf enable {
    age.secrets."soloist/api-key" = lib.mkIf haveSecret {file = secretFile;};

    services.soloist = {
      enable = true;
      deviceName = "spotify_player";
      apiKeyFile = lib.mkIf haveSecret config.age.secrets."soloist/api-key".path;
    };
  }
