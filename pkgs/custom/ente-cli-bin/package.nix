# Upstream ente-cli release binary. nixpkgs-2605 (the last set evaluating on
# x86_64-darwin) ships v0.2.3, which lacks `ente auth` subcommands (added in >= 0.3).
{
  lib,
  stdenvNoCC,
  sources,
  ...
}: let
  source = sources."ente-cli-${stdenvNoCC.hostPlatform.system}";
in
  stdenvNoCC.mkDerivation {
    pname = "ente-cli";
    inherit (source) version src;
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall
      install -Dm755 ente $out/bin/ente
      runHook postInstall
    '';

    meta = {
      description = "Command line utility for Ente (Photos & Auth)";
      homepage = "https://github.com/ente-io/ente";
      license = lib.licenses.agpl3Only;
      platforms = ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "ente";
    };
  }
