{config, ...}: {
  home.sessionVariables = let
    HOME = "${config.home.homeDirectory}";
    local = "${HOME}/.local";
  in {
    inherit HOME;
    XDG_CONFIG_HOME = "${config.xdg.configHome}";
    XDG_CACHE_HOME = "${config.xdg.cacheHome}";
    XDG_STATE_HOME = "${config.xdg.stateHome}";
    XDG_DATA_HOME = "${config.xdg.dataHome}";
    BIN_HOME = "${local}/bin";
    LANG = "${config.home.language.base}";
    VISUAL = "${config.home.sessionVariables.EDITOR}";

    # Relocate tools without dedicated Nix modules away from ~/.
    PLATFORMIO_CORE_DIR = "${config.xdg.dataHome}/platformio";
    BUILDCACHE_DIR = "${config.xdg.cacheHome}/buildcache";
    MPLCONFIGDIR = "${config.xdg.cacheHome}/matplotlib";
    PERL_CPANM_HOME = "${config.xdg.cacheHome}/cpanm";
    PERL_LOCAL_LIB_ROOT = "${config.xdg.dataHome}/perl5";
  };

  home.shellAliases = {
    dt = "builtin cd ${config.home.homeDirectory}/Desktop/";
    dl = "builtin cd ${config.home.homeDirectory}/Downloads/";
  };

  home.sessionPath = [
    "${config.home.sessionVariables.BIN_HOME}"
  ];
}
