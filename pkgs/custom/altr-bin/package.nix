# Altare's altr CLI (altare.gg). Upstream ships prebuilt binaries only, with no
# GitHub releases, so nvfetcher can't track it: bump version and hashes by hand
# from https://altare.gg/downloads/altr/<version>/SHA256SUMS.
#
# altare.gg answers CI runners with a 403, so a build-time fetch broke every home
# built there. This installs a launcher instead: the first run on a host
# downloads the pinned binary, checks its hash and keeps it in the user's cache.
{
  lib,
  stdenvNoCC,
  writeShellApplication,
  coreutils,
  curl,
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
  sha256 = builtins.convertHash {
    inherit (platform) hash;
    toHashFormat = "base16";
  };
in
  writeShellApplication {
    name = "altr";
    derivationArgs = {inherit version;};
    runtimeInputs = [coreutils curl];
    text = ''
      dir=''${XDG_CACHE_HOME:-$HOME/.cache}/altr/${version}
      bin=$dir/altr
      if [ ! -x "$bin" ]; then
        mkdir -p "$dir"
        tmp=$(mktemp "$dir/.altr.XXXXXX")
        trap 'rm -f "$tmp"' EXIT
        echo "altr: downloading ${version} (first run)" >&2
        curl --fail --silent --show-error --location --output "$tmp" \
          "https://altare.gg/downloads/altr/${version}/altr-${platform.asset}"
        if ! echo "${sha256}  $tmp" | sha256sum --check --status; then
          echo "altr: the download doesn't match the pinned hash" >&2
          exit 1
        fi
        chmod 755 "$tmp"
        mv "$tmp" "$bin"
      fi
      exec "$bin" "$@"
    '';

    meta = {
      description = "Command line client for the Altare cloud platform (fetched on first run)";
      homepage = "https://docs.altare.gg/cli";
      license = lib.licenses.unfree;
      platforms = builtins.attrNames platforms;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "altr";
    };
  }
