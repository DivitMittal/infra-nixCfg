# Upstream Bitwarden Secrets Manager CLI (`bws`) release binary.
# Avoids long Rust source builds on x86_64-darwin and stays ahead of nixpkgs-2605.
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
  ...
}: let
  version = "2.1.0";
  platforms = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      hash = "sha256-9Z7hUOQrghKNQ3CH6brJIAU8a/3cuWDSDOk4blrJu6Y=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-musl";
      hash = "sha256-6w8a5h0cO3QkTShBIzJ24Fx36L5NoZftkPxiSDhwBeE=";
    };
    x86_64-darwin = {
      target = "x86_64-apple-darwin";
      hash = "sha256-b2JrOXE2iQKvG5hHwCeRobRmaWnXVh4gR2gc3teZdTc=";
    };
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-nLHBxuYWTYOy4zmIO6ArTLs3GIzppISxzoJJRDFj4GY=";
    };
  };
  platform = platforms.${stdenvNoCC.hostPlatform.system};
in
  stdenvNoCC.mkDerivation {
    pname = "bws";
    inherit version;

    src = fetchurl {
      url = "https://github.com/bitwarden/sdk-sm/releases/download/bws-v${version}/bws-${platform.target}-${version}.zip";
      inherit (platform) hash;
    };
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
      platforms = builtins.attrNames platforms;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "bws";
    };
  }
