{
  config,
  pkgs,
  hostPlatform,
  lib,
  ...
}: let
  deferCreative = config.infra.lazyPackages.creative;
  musescorePkg =
    if hostPlatform.isDarwin
    then pkgs.brewCasks.musescore
    else pkgs.musescore;
in {
  home.packages =
    (
      if !deferCreative
      then [musescorePkg]
      else if hostPlatform.isDarwin
      then [
        (lib.custom.mkDeferredDarwinApp pkgs {
          package = musescorePkg;
          appName = "MuseScore 4";
        })
      ]
      else []
    )
    ++ lib.optionals hostPlatform.isDarwin [
      ## inMusic (Akai Professional, AIR Music Technology) installer/manager
      (
        if deferCreative
        then
          lib.custom.mkDeferredDarwinApp pkgs {
            package = pkgs.brewCasks.inmusic-software-center;
            appName = "inMusic Software Center";
          }
        else pkgs.brewCasks.inmusic-software-center
      )
    ];

  programs.deferredApps.extraApps = lib.mkIf (hostPlatform.isLinux && deferCreative) {
    musescore = {
      package = musescorePkg;
      categories = ["AudioVideo" "Audio"];
    };
  };

  ## Vendor plugin/instrument managers kept on Homebrew:
  ## - native-access: unversioned "latest" download (brew-nix can't pin its
  ##   hash) and a privileged helper
  ## - mpluginmanager: .pkg installer
  homebrew.casks = lib.optionals hostPlatform.isDarwin [
    "native-access" # Native Instruments (Kontakt, Komplete)
    "mpluginmanager" # MeldaProduction
  ];

  homebrew.mas = lib.optionals hostPlatform.isDarwin [
    # {
    #   name = "Capo"; # song transcription / slow-down
    #   id = 696977615;
    # }
  ];
}
