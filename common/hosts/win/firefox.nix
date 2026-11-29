## Firefox on Windows: the shared firefox-nixCfg profile (Betterfox, search,
## userChrome/userContent, fx-autoconfig, policies), deployed by that flake's
## own nix-win module. It also installs Firefox from scoop's extras bucket.
{inputs, ...}: {
  imports = [inputs.firefox-nixCfg.winModules.default];
  programs.firefox-nixCfg.enable = true;
}
