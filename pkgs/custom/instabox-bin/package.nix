# instabox CLI (instabox.sh). Upstream publishes only to npm; the tarball carries
# the Go CLI for every platform under cli/ with a SHA256SUMS. Install the binary
# directly: the npm wrapper (bin/instabox.mjs) copies it onto PATH and edits shell
# startup files, which home-manager already handles. Tracked by nvfetcher.
{
  lib,
  stdenvNoCC,
  sources,
  ...
}: let
  assets = {
    x86_64-linux = "linux-amd64";
    aarch64-linux = "linux-arm64";
    x86_64-darwin = "darwin-amd64";
    aarch64-darwin = "darwin-arm64";
  };
  asset = "instabox-${assets.${stdenvNoCC.hostPlatform.system}}";
in
  stdenvNoCC.mkDerivation {
    pname = "instabox";
    inherit (sources.instabox) version src;
    sourceRoot = "package";

    installPhase = ''
      runHook preInstall
      (cd cli && grep " ${asset}\$" SHA256SUMS | sha256sum -c -)
      install -Dm755 cli/${asset} $out/bin/instabox
      runHook postInstall
    '';

    meta = {
      description = "CLI for instabox remote dev boxes";
      homepage = "https://www.npmjs.com/package/instabox";
      license = lib.licenses.asl20;
      platforms = builtins.attrNames assets;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "instabox";
    };
  }
