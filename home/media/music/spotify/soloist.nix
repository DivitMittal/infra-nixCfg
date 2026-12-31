{
  inputs,
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}: let
  # Enable on all Darwin hosts. On aarch64-darwin soloist-bin is native; on
  # x86_64-darwin it wraps the Windows soloist.exe with Wine Staging, so defer
  # realization alongside Wine when infra.lazyPackages.wine is enabled.
  # The launchd agent is on-demand (RunAtLoad = false, KeepAlive = false) and
  # started via launchdeck / launchctl (or spawned by spotatui).
  # Note: upstream spotify/soloist#3 currently caps streams at 160 kbps Vorbis.
  enable = hostPlatform.isDarwin;
  deferSoloist = hostPlatform.isx86_64 && config.infra.lazyPackages.wine;
  soloistPkg =
    if deferSoloist
    then lib.custom.mkDeferredDarwinBin pkgs {package = pkgs.customDarwin.soloist-bin;}
    else pkgs.customDarwin.soloist-bin;
  secretFile = inputs.secrets + "/secrets/media/soloist-api-key.age";
  # Lets hosts evaluate before the secret has been created.
  haveSecret = builtins.pathExists secretFile;
in
  lib.mkIf enable {
    age.secrets."soloist/api-key" = lib.mkIf haveSecret {file = secretFile;};

    services.soloist = {
      enable = true;
      package = soloistPkg;
      deviceName = "spotify_player";
      apiKeyFile = lib.mkIf haveSecret config.age.secrets."soloist/api-key".path;
    };
  }
