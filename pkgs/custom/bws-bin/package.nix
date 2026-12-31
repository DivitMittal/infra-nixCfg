# Upstream Bitwarden Secrets Manager CLI (`bws`) release binary.
# Avoids long Rust source builds on x86_64-darwin and stays ahead of nixpkgs-2605.
{
  lib,
  stdenvNoCC,
  sources,
  unzip,
  ...
}: let
  source = sources."bws-${stdenvNoCC.hostPlatform.system}";
in
  stdenvNoCC.mkDerivation {
    pname = "bws";
    inherit (source) version src;
    sourceRoot = ".";
    nativeBuildInputs = [unzip];

    installPhase = ''
      runHook preInstall
      install -Dm755 bws $out/bin/bws
      runHook postInstall
    '';

    meta = {
      description = "Bitwarden Secrets Manager CLI";
      homepage = "https://github.com/bitwarden/sdk-sm";
      license = lib.licenses.unfree;
      platforms = ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "bws";
    };
  }
