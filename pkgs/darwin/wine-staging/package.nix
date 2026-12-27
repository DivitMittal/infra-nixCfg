{
  stdenvNoCC,
  lib,
  fetchurl,
  gnutar,
  xz,
  ...
}:
## Gcenx's unsigned macOS Wine Staging build; Homebrew disabled every wine cask
## on 2026-09-01 (fails_gatekeeper_check), and a Nix store copy carries no
## quarantine xattr so Gatekeeper doesn't block it.
## Wine 11+ uses unified WoW64 mode (no separate `wine64` binary).
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "wine-staging";
  version = "11.23";

  src = fetchurl {
    url = "https://github.com/Gcenx/macOS_Wine_builds/releases/download/${finalAttrs.version}/wine-staging-${finalAttrs.version}-macos-x64.tar.xz";
    hash = "sha256-oO0euRvbkOJVxixK1gUhrEt7iLu4dZd1xh2JIe9e7WM=";
  };

  nativeBuildInputs = [
    gnutar
    xz
  ];

  unpackPhase = ''
    runHook preUnpack
    tar -xf "$src"
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;
  # Preserve upstream bundle layout and avoid invalidating signatures/rpaths.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    cp -R "Wine Staging.app" "$out/Applications/Wine Staging.app"
    runHook postInstall
  '';

  meta = {
    description = "Compatibility layer capable of running Windows applications (Gcenx staging build)";
    homepage = "https://github.com/Gcenx/macOS_Wine_builds";
    license = lib.licenses.lgpl21Plus;
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    platforms = lib.platforms.darwin;
    maintainers = with lib.maintainers; [DivitMittal];
    mainProgram = "wine";
  };
})
