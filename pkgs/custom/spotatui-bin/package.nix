{
  stdenvNoCC,
  lib,
  fetchurl,
  ...
}: let
  version = "0.49.0";
  # Release binaries are the full build (Soloist engine, all sources); the
  # flake/cargo default omits Soloist.
  assets = {
    aarch64-darwin = {
      name = "macos-aarch64";
      hash = "sha256-8jueMD4zqw+X8A9I5MgrWIp8/bGzSlz64hhQ1vg1Xqg=";
    };
    x86_64-darwin = {
      name = "macos-x86_64";
      hash = "sha256-fVnxY9bmYVMR2zpLbLtBlKPjUBzG8vblPNzFx6m+Nmo=";
    };
    # Linux assets (linux-x86_64 / linux-aarch64) need autoPatchelf plus
    # runtime libs; add them here when a Linux host wants spotatui.
  };
  asset = assets.${stdenvNoCC.hostPlatform.system} or (throw "spotatui-bin: unsupported system");
in
  stdenvNoCC.mkDerivation {
    pname = "spotatui";
    inherit version;

    src = fetchurl {
      url = "https://github.com/LargeModGames/spotatui/releases/download/v${version}/spotatui-${asset.name}.tar.gz";
      inherit (asset) hash;
    };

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
      platforms = lib.attrNames assets;
      maintainers = with lib.maintainers; [DivitMittal];
      mainProgram = "spotatui";
    };
  }
