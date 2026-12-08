{
  stdenvNoCC,
  lib,
  fetchurl,
  ...
}:
# Spotify Soloist: Spotify's official headless Spotify Connect receiver.
# Uses the same playback engine (and DRM) as Spotify.app, so it is unaffected
# by the librespot "audio key error 0 1" block, and streams lossless.
#
# Spotify publishes a single unversioned URL and each build expires 90 days
# after its build date (exit code 10). Refresh with:
#   nix store prefetch-file https://soloist-builds.spotifycdn.com/soloist_release_osx_arm64.tar.gz
# and bump `version` from CHANGELOG.md inside the tarball.
stdenvNoCC.mkDerivation {
  pname = "soloist";
  version = "2.0.0";

  src = fetchurl {
    url = "https://soloist-builds.spotifycdn.com/soloist_release_osx_arm64.tar.gz";
    hash = "sha256-c6lo7nSx9j311WwhDTTpzOBng0g4BaYx6mZ5XluUbi4=";
  };

  sourceRoot = ".";

  # Signed binary; fixup would invalidate the signature
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -Dm555 soloist "$out/bin/soloist"
    install -Dm444 CHANGELOG.md "$out/share/doc/soloist/CHANGELOG.md"
    runHook postInstall
  '';

  meta = {
    description = "Spotify's official headless Spotify Connect client";
    homepage = "https://developer.spotify.com/documentation/soloist";
    license = lib.licenses.unfree;
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    # Spotify ships no Intel macOS build
    platforms = ["aarch64-darwin"];
    maintainers = with lib.maintainers; [DivitMittal];
    mainProgram = "soloist";
  };
}
