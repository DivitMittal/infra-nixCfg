# Upstream ente-cli release binary. nixpkgs-2605 (the last set evaluating on
# x86_64-darwin) ships v0.2.3, which lacks `ente auth` subcommands (added in >= 0.3).
{
  lib,
  stdenvNoCC,
  fetchurl,
  ...
}: let
  version = "0.4.9";
  platforms = {
    x86_64-linux = {
      asset = "linux-amd64";
      hash = "sha256-WKwpv6rKVCJc0MGThavmi/Y2Qbm7Ku8dUt3/J4M54C4=";
    };
    aarch64-linux = {
      asset = "linux-arm64";
      hash = "sha256-sVixhzGnOAfASZzRCu4Txfz57mG/ZB5ZAJx3zotPoeI=";
    };
    x86_64-darwin = {
      asset = "macos-amd64";
      hash = "sha256-1DmNYTYKurOx25mTbREo9ka2Wp39wisU85kRzFpOmHg=";
    };
    aarch64-darwin = {
      asset = "macos-arm64";
      hash = "sha256-DQY644sVBEKZRGid7j2gTOePbrz9z5cMVuHlMEkGSsw=";
    };
  };
  platform = platforms.${stdenvNoCC.hostPlatform.system};
in
  stdenvNoCC.mkDerivation {
    pname = "ente-cli";
    inherit version;

    src = fetchurl {
      url = "https://github.com/ente-io/ente/releases/download/ente-cli-v${version}/ente-cli-v${version}-${platform.asset}.tar.gz";
      inherit (platform) hash;
    };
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
      platforms = builtins.attrNames platforms;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "ente";
    };
  }
