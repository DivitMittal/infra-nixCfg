{
  stdenvNoCC,
  lib,
  fetchurl,
  unzip,
  runtimeShell,
  customDarwin,
  ...
}: let
  inherit (stdenvNoCC.hostPlatform) isx86_64;
  version = "2.1.1";

  src =
    if isx86_64
    then
      fetchurl {
        url = "https://soloist-builds.spotifycdn.com/soloist_release_windows_x86_64.zip";
        hash = "sha256-6HjStMY9ELaOP5UaGEuTSrYC4HcnQD0Boy41djMe2eE=";
      }
    else
      fetchurl {
        url = "https://soloist-builds.spotifycdn.com/soloist_release_osx_arm64.tar.gz";
        hash = "sha256-2HKu0+72T3eu1EOHz0fvG2ig/AhX9WQiNOdlUXrH6zU=";
      };

  wineBin = "${customDarwin.wine-staging}/Applications/Wine Staging.app/Contents/Resources/wine/bin/wine";
in
  # Spotify Soloist: Spotify's official headless Spotify Connect receiver.
  # Uses the same playback engine (and DRM) as Spotify.app, so it is unaffected
  # by the librespot "audio key error 0 1" block.
  #
  # Spotify publishes no Intel macOS build, so on x86_64-darwin this wraps the
  # official Windows x86_64 `soloist.exe` with Wine Staging (CoreAudio backend).
  # Note: upstream spotify/soloist#3 currently caps streams at 160 kbps Vorbis
  # on all platforms (native and Wine) due to a server-side playback-settings
  # override.
  #
  # Spotify publishes unversioned URLs and each build expires 90 days after its
  # build date (exit code 10). Refresh with:
  #   nix store prefetch-file https://soloist-builds.spotifycdn.com/soloist_release_osx_arm64.tar.gz
  #   nix store prefetch-file https://soloist-builds.spotifycdn.com/soloist_release_windows_x86_64.zip
  # and bump `version` from CHANGELOG.md inside the archive.
  stdenvNoCC.mkDerivation {
    pname = "soloist";
    inherit version src;

    nativeBuildInputs = lib.optional isx86_64 unzip;

    sourceRoot = ".";

    # Signed binary; fixup would invalidate the signature.
    dontFixup = true;

    installPhase =
      if isx86_64
      then ''
        runHook preInstall
        install -Dm555 soloist.exe "$out/libexec/soloist/soloist.exe"
        install -Dm444 CHANGELOG.md "$out/share/doc/soloist/CHANGELOG.md"
        install -Dm444 THIRD_PARTY_LICENSES.txt "$out/share/doc/soloist/THIRD_PARTY_LICENSES.txt"
        mkdir -p "$out/bin"
        install -Dm555 ${./soloist-wine.sh} "$out/bin/soloist"
        substituteInPlace "$out/bin/soloist" \
          --replace-fail "@runtimeShell@" "${runtimeShell}" \
          --replace-fail "@wineBin@" "${wineBin}" \
          --replace-fail "@out@" "$out"
        runHook postInstall
      ''
      else ''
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
      platforms = [
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      maintainers = with lib.maintainers; [DivitMittal];
      mainProgram = "soloist";
    };
  }
