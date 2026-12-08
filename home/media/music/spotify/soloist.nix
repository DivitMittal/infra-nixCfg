{
  inputs,
  config,
  lib,
  hostPlatform,
  ...
}: let
  # Spotify ships Soloist for Apple Silicon only (no x86_64-darwin build).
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
