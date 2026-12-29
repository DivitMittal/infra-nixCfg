{
  lib,
  stdenv,
  fetchurl,
}:
# nixpkgs only ships edid-decode through v4l-utils, which is Linux-only. The
# decoder itself is portable C++, so build just that directory.
stdenv.mkDerivation (finalAttrs: {
  pname = "edid-decode";
  version = "1.32.0";

  src = fetchurl {
    url = "https://linuxtv.org/downloads/v4l-utils/v4l-utils-${finalAttrs.version}.tar.xz";
    hash = "sha256-aCiCihd3VSbrk/slipKU0dEHPWM8NE3XHs1Oeh/7ffw=";
  };

  sourceRoot = "v4l-utils-${finalAttrs.version}/utils/edid-decode";

  # The no-I2C stub lags the real prototype, breaking every non-Linux build.
  postPatch = ''
    substituteInPlace edid-decode.h --replace-fail \
      'static inline int read_edid(int adapter_fd, unsigned char *edid) {' \
      'static inline int read_edid(int adapter_fd, unsigned char *edid, bool silent = false) {'
    substitute edid-decode.1.in edid-decode.1 \
      --replace-quiet '@PACKAGE_VERSION@' '${finalAttrs.version}'
    rm ddc.cpp # Linux i2c-dev only
  '';

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild

    $CXX -std=c++17 -O2 -Wno-deprecated-declarations \
      -DPACKAGE_VERSION='"${finalAttrs.version}"' \
      -DGIT_COMMIT_CNT= -DGIT_SHA= -DGIT_COMMIT_DATE= \
      *.cpp -o edid-decode

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    install -Dm755 edid-decode "$out/bin/edid-decode"
    install -Dm644 edid-decode.1 -t "$out/share/man/man1"

    runHook postInstall
  '';

  meta = {
    description = "Decode and conformance-check monitor EDID data";
    homepage = "https://git.linuxtv.org/v4l-utils.git";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [DivitMittal];
    platforms = lib.platforms.darwin;
    mainProgram = "edid-decode";
  };
})
