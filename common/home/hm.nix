{
  config,
  lib,
  hostPlatform,
  ...
}: {
  programs.home-manager.enable = true; # home-manager standalone

  home.stateVersion = lib.mkDefault "26.05";

  home = {
    username = lib.mkDefault config.hostSpec.username;
    homeDirectory = lib.mkDefault config.hostSpec.home;
    preferXdgDirectories = true;
    # x86_64-darwin builds packages from the nixpkgs-2605 pin on purpose (see
    # flake/builders/mkCfg.nix), so the version mismatch there is expected.
    enableNixpkgsReleaseCheck = hostPlatform.system != "x86_64-darwin";
    language.base = "en_US.UTF-8";
  };

  ## home-manager manual
  manual = {
    html.enable = true;
    manpages.enable = true;
    json.enable = false;
  };

  xdg.enable = true;
  news.display = "show";
}
