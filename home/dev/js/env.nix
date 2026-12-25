{
  config,
  pkgs,
  ...
}: {
  home.sessionVariables = {
    npm_config_cache = "${config.xdg.cacheHome}/npm";
    npm_config_prefix = "${config.xdg.dataHome}/npm";
    BUN_INSTALL = "${config.xdg.dataHome}/bun";
    BUN_INSTALL_CACHE_DIR = "${config.xdg.cacheHome}/bun";
  };

  # npm configuration
  programs.npm = {
    enable = true;
    package = pkgs.nodejs;
    settings = {
      fund = false; # Disable funding messages
      audit = false; # Disable audit warnings
    };
  };

  programs.bun = {
    enable = true;
    package = pkgs.bun;

    enableGitIntegration = true;

    settings = {
      telemetry = false;
    };
  };
}
