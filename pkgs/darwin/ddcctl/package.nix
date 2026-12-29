{
  lib,
  stdenv,
  sources,
}:
stdenv.mkDerivation {
  inherit (sources.ddcctl) pname src version;

  installPhase = ''
    runHook preInstall

    install -Dm755 bin/release/ddcctl "$out/bin/ddcctl"

    runHook postInstall
  '';

  meta = {
    description = "DDC/CI monitor control CLI (brightness, contrast, volume, input) for Intel Macs";
    homepage = "https://github.com/kfix/ddcctl";
    license = lib.licenses.gpl3Only;
    maintainers = with lib.maintainers; [DivitMittal];
    platforms = ["x86_64-darwin"];
    mainProgram = "ddcctl";
  };
}
