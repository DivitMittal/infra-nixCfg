# Altare's altr CLI (altare.gg). Upstream ships prebuilt binaries only, with no
# GitHub releases, so nvfetcher can't track it: bump version and hashes by hand
# from https://altare.gg/downloads/altr/<version>/SHA256SUMS.
{
  lib,
  stdenvNoCC,
  fetchurl,
  ...
}: let
  version = "0.8.1";
  platforms = {
    x86_64-linux = {
      asset = "linux-amd64";
      hash = "sha256-DklJGgHW2Sld21RbA5awKuUT+ZF0pl1TamRVi2gYGLQ=";
    };
    aarch64-linux = {
      asset = "linux-arm64";
      hash = "sha256-mrFNUwVz1GSrCQON9pKb4JO4CvdILVx1/9hIl/lrC9c=";
    };
    x86_64-darwin = {
      asset = "darwin-amd64";
      hash = "sha256-/Hjq4WoZusL8sflMDNLw1ULUlS55BI83tIwIJoAskZs=";
    };
    aarch64-darwin = {
      asset = "darwin-arm64";
      hash = "sha256-qJRMBpmO8vdeTVWpxP+esD0EphOWd6tIj9lwPPycEDA=";
    };
  };
  platform = platforms.${stdenvNoCC.hostPlatform.system};
in
  stdenvNoCC.mkDerivation {
    pname = "altr";
    inherit version;

    src = fetchurl {
      url = "https://altare.gg/downloads/altr/${version}/altr-${platform.asset}";
      inherit (platform) hash;
    };
    dontUnpack = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 $src $out/bin/altr
      runHook postInstall
    '';

    meta = {
      description = "Command line client for the Altare cloud platform";
      homepage = "https://docs.altare.gg/cli";
      license = lib.licenses.unfree;
      platforms = builtins.attrNames platforms;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "altr";
    };
  }
