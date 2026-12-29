# Meta's Muse Code CLI/TUI (`muse`), proprietary release binary.
# No npm/PyPI package exists (@muse-code/sdk is only the SDK), so we pull the
# native binary the official launcher (https://api.meta.ai/muse-launcher.sh)
# downloads. Update: query
#   https://api.meta.ai/muse-code/channels/muse-stable  -> version + manifest_url
# then take artifacts.<platform>.checksum from the manifest
# (`nix hash convert --hash-algo sha256 --to sri <hex>`).
{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  autoPatchelfHook,
  stdenv,
  ...
}: let
  version = "1.5.0-R11039.1";
  platforms = {
    x86_64-linux = {
      file = "muse-x86-linux";
      hash = "sha256-fboB0QZaRl8w25ogQswlfP11SXXzQxPib0roq1JAQo0=";
    };
    aarch64-linux = {
      file = "muse-aarch64-linux";
      hash = "sha256-+T1Q938oNE/jyhDRXNMRFAiOQdJp5bA6idU2KvFphmY=";
    };
    x86_64-darwin = {
      file = "muse-x86-macos";
      hash = "sha256-FOdshTsO0YRC6qlKxuqORoJmLPhRnqU1ZruLPfrtVXw=";
    };
    aarch64-darwin = {
      file = "muse-aarch64-macos";
      hash = "sha256-Fr1Rw/+8F19gU3o2TIelJ376AA5ocD6uoyMSwtX6siM=";
    };
  };
  platform = platforms.${stdenvNoCC.hostPlatform.system};
in
  stdenvNoCC.mkDerivation {
    pname = "muse-code";
    inherit version;

    src = fetchurl {
      url = "https://lookaside.facebook.com/lookaside/muse/download/?channel=muse&version=${version}&file=${platform.file}";
      name = "${platform.file}-${version}";
      inherit (platform) hash;
    };

    dontUnpack = true;
    # Bundled runtime binary: stripping can corrupt embedded payloads.
    dontStrip = true;

    nativeBuildInputs =
      [makeWrapper]
      ++ lib.optional stdenvNoCC.hostPlatform.isLinux autoPatchelfHook;
    buildInputs = lib.optional stdenvNoCC.hostPlatform.isLinux stdenv.cc.cc.lib;

    installPhase = ''
      runHook preInstall
      install -Dm755 $src $out/libexec/muse
      # Nix owns updates; keep the store copy immutable.
      makeWrapper $out/libexec/muse $out/bin/muse \
        --set-default MUSE_NO_AUTO_UPDATE 1
      runHook postInstall
    '';

    meta = {
      description = "Muse Code, Meta's terminal coding agent (CLI/TUI)";
      homepage = "https://dev.meta.ai/docs/muse-code";
      license = lib.licenses.unfree;
      platforms = builtins.attrNames platforms;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "muse";
    };
  }
