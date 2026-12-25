{
  config,
  pkgs,
  hostPlatform,
  lib,
  ...
}: let
  deferWine = config.infra.lazyPackages.wine;

  ## Gcenx's unsigned build; Homebrew disabled every wine cask on 2026-09-01
  ## (fails_gatekeeper_check), but brew-nix still fetches it and a nix store
  ## copy carries no quarantine xattr, so Gatekeeper doesn't block it.
  ## brew-api still names the 11.16 asset wine-staging-11.16-osx64.tar.xz, which
  ## Gcenx replaced with wine-staging-11.16-macos-x64.tar.xz (same sha256).
  wineApp = pkgs.brewCasks."wine@staging".overrideAttrs (_: {
    version = "11.16";
    src = pkgs.fetchurl {
      url = "https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.16/wine-staging-11.16-macos-x64.tar.xz";
      sha256 = "cd68f230c773a761b8a0423a08c51fbe49e89b6e52246f3866898d259a4988c6";
    };
  });
  wineBin = "${wineApp}/Applications/Wine Staging.app/Contents/Resources/wine/bin";

  ## brew-nix only exposes a `wine@staging` launcher; put the CLI tools
  ## (wine, winecfg, wineserver, ...) on PATH as exec wrappers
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

  wineCliNames = [
    "wine"
    "wine64"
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
