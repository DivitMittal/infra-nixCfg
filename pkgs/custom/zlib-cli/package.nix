{
  lib,
  stdenvNoCC,
  sources,
}: let
  source = sources."zlib-cli-${stdenvNoCC.hostPlatform.system}";
in
  stdenvNoCC.mkDerivation {
    pname = "zlib-cli";
    inherit (source) version src;
    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    installPhase = ''
      runHook preInstall
      install -Dm755 zlib "$out/bin/zlib"
      runHook postInstall
    '';
    meta = {
      description = "A command-line tool for Z-Library";
      homepage = "https://github.com/heartleo/zlib";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      mainProgram = "zlib";
    };
  }
