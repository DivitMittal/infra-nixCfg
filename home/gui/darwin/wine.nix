{
  config,
  pkgs,
  hostPlatform,
  lib,
  ...
}: let
  deferWine = config.infra.lazyPackages.wine;

  wineApp = pkgs.customDarwin.wine-staging;
  wineBin = "${wineApp}/Applications/Wine Staging.app/Contents/Resources/wine/bin";

  ## Put the CLI tools (wine, winecfg, wineserver, ...) on PATH as exec wrappers.
  wine-staging = pkgs.symlinkJoin {
    name = "wine-staging-${wineApp.version}";
    paths = [wineApp];
    postBuild = ''
      for tool in "${wineBin}"/*; do
        printf '#!/bin/sh\nexec "%s" "$@"\n' "$tool" > "$out/bin/$(basename "$tool")"
        chmod +x "$out/bin/$(basename "$tool")"
      done
    '';
  };

  # Wine 11+ ships unified WoW64 (`wine` only, no `wine64`).
  wineCliNames = [
    "wine"
    "wineboot"
    "winecfg"
    "wineconsole"
    "winedbg"
    "winefile"
    "winemine"
    "winepath"
    "wineserver"
    "msiexec"
    "regedit"
    "regsvr32"
  ];
in {
  home.sessionVariables.WINEPREFIX = lib.mkIf hostPlatform.isDarwin "${config.xdg.dataHome}/wineprefixes/default";

  home.packages = lib.optionals hostPlatform.isDarwin [
    (
      if deferWine
      then
        lib.custom.mkDeferredDarwinApp pkgs {
          package = wineApp;
          appName = "Wine Staging";
          binLinks = lib.genAttrs wineCliNames (bin: "Applications/Wine Staging.app/Contents/Resources/wine/bin/${bin}");
        }
      else wine-staging
    )
  ];
}
