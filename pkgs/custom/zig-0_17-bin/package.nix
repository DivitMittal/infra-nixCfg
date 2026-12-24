{
  lib,
  stdenvNoCC,
  fetchurl,
}: let
  version = "0.17.1";
  platform = stdenvNoCC.hostPlatform.system;
  sourcesByPlatform = {
    x86_64-linux = {
      url = "https://ziglang.org/download/${version}/zig-x86_64-linux-${version}.tar.xz";
      hash = "sha256-NYGGPjy8/Q/ODvxoLOfp6T2pZmipd3kdNWom0qfpsXo=";
    };
    aarch64-linux = {
      url = "https://ziglang.org/download/${version}/zig-aarch64-linux-${version}.tar.xz";
      hash = "sha256-oVRtVkbrGEQ3kY1mNcprdioOiJ6sCc73IO56HtP+d5U=";
    };
    x86_64-darwin = {
      url = "https://ziglang.org/download/${version}/zig-x86_64-macos-${version}.tar.xz";
      hash = "sha256-mvB7IDGfvQyS7katI+gdangrGq6iz7jcv/NfHSx927c=";
    };
    aarch64-darwin = {
      url = "https://ziglang.org/download/${version}/zig-aarch64-macos-${version}.tar.xz";
      hash = "sha256-dfG8eh6YUvF+yaDBiV92fE7FbUa8ioNJIO7OHQNZ3Y0=";
    };
  };
  source =
    sourcesByPlatform.${platform}
    or (throw "zig-0_17-bin: unsupported platform ${platform}");
in
  stdenvNoCC.mkDerivation {
    pname = "zig-0_17-bin";
    inherit version;

    src = fetchurl {
      inherit (source) url hash;
    };

    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/libexec/zig $out/bin
      cp -r zig lib $out/libexec/zig/
      ln -s ../libexec/zig/zig $out/bin/zig
      runHook postInstall
    '';

    meta = {
      description = "Zig ${version} prebuilt compiler binary (for packages requiring Zig 0.17)";
      homepage = "https://ziglang.org/";
      license = lib.licenses.mit;
      platforms = builtins.attrNames sourcesByPlatform;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      mainProgram = "zig";
    };
  }
