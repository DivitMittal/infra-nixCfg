## Vicinae launcher on every Windows host: scoop install, shared settings,
## and vicinae-server autostart at login.
##
## Config layout (%LOCALAPPDATA%\vicinae\config):
##   nix.json      Nix-owned settings from lib/vicinae.nix (shared with HM).
##   settings.json Only {"imports":["nix.json"]}. Vicinae resolves relative
##                 imports against the importing file's directory
##                 (Manager::resolvePath in src/server/src/config/config.cpp),
##                 and the GUI writes its own changes on top, so user tweaks
##                 still win over nix.json.
## Why not VICINAE_OVERRIDES: it is split on ':' which mangles Windows drive
## paths (C:\...), and DSC cannot set User-scope env vars anyway.
{
  config,
  self,
  ...
}: let
  home = config.win.user.homeDirectory;
in {
  win.scoop.packages.vicinae.bucket = "extras";

  win.files = {
    "vicinae/config/nix.json" = {
      targetRoot = "appdata-local";
      text = builtins.toJSON (import (self + "/lib/vicinae.nix") {});
    };
    "vicinae/config/settings.json" = {
      targetRoot = "appdata-local";
      text = builtins.toJSON {imports = ["nix.json"];};
    };
  };

  # HKCU Run key, so no elevation needed. Points at the scoop "current"
  # junction so upgrades do not break it.
  win.dsc.resource."Microsoft.Windows/Registry"."Vicinae Autostart" = {
    keyPath = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run";
    valueName = "Vicinae";
    valueData.String = "\"${home}\\scoop\\apps\\vicinae\\current\\bin\\vicinae-server.exe\"";
  };
}
