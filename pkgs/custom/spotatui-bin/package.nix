{
  stdenvNoCC,
  lib,
  sources,
  ...
}: let
  # Release binaries are the full build (Soloist engine, all sources); the
  # flake/cargo default omits Soloist. Linux assets need autoPatchelf plus
  # runtime libs; add them to nvfetcher.toml when a Linux host wants spotatui.
  source = sources."spotatui-${stdenvNoCC.hostPlatform.system}" or (throw "spotatui-bin: unsupported system");
in
  stdenvNoCC.mkDerivation {
    pname = "spotatui";
    inherit (sources.spotatui-aarch64-darwin) version;
    inherit (source) src;

    sourceRoot = ".";

    nativeBuildInputs = [];

    installPhase = ''
      runHook preInstall
      install -Dm755 spotatui "$out/bin/spotatui"
      runHook postInstall
    '';

    meta = {
      description = "Spotify TUI client (release build with the Soloist engine)";
      homepage = "https://github.com/LargeModGames/spotatui";
      license = lib.licenses.mit;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      platforms = ["x86_64-darwin" "aarch64-darwin"];
      maintainers = with lib.maintainers; [DivitMittal];
      mainProgram = "spotatui";
    };
  }
