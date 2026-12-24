{
  lib,
  stdenv,
  sources,
}:
stdenv.mkDerivation {
  inherit (sources.displayplacer) pname src;
  version = lib.removePrefix "v" sources.displayplacer.version;

  sourceRoot = "source/src";

  installPhase = ''
    runHook preInstall

    install -Dm755 displayplacer "$out/bin/displayplacer"

    runHook postInstall
  '';

  meta = {
    description = "CLI to set display resolution, HiDPI scaling, refresh rate, rotation and arrangement";
    homepage = "https://github.com/jakehilborn/displayplacer";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [DivitMittal];
    platforms = lib.platforms.darwin;
    mainProgram = "displayplacer";
  };
}
