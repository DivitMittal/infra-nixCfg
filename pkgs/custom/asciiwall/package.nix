{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  zstd,
  wayland,
  libxkbcommon,
  vulkan-loader,
  libGL,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "asciiwall";
  version = "0.3.0";

  src = fetchFromGitHub {
    owner = "dungz3us";
    repo = "asciiwall";
    tag = "v${finalAttrs.version}";
    hash = "sha256-XaX6Q3MrE7e7kkBpWawnWVbWKwRfsqwSx5EqG0LydZI=";
  };

  cargoHash = "sha256-wW2Tt4yXjULddvmaV8jDdAqNRbXck4c8UZWNDWQ9hLY=";

  # Only the CLI, which also runs the wallpaper daemon. Leaves out the egui app.
  cargoBuildFlags = ["-p" "asciiwall"];
  # Testing the daemon too would compile wgpu a second time.
  cargoTestFlags = ["-p" "asciiwall-core" "-p" "asciiwall-config"];

  nativeBuildInputs = [pkg-config];
  buildInputs = [zstd] ++ lib.optionals stdenv.hostPlatform.isLinux [wayland];

  # winit and wgpu dlopen these.
  postFixup = lib.optionalString stdenv.hostPlatform.isLinux ''
    patchelf --add-rpath ${lib.makeLibraryPath [wayland libxkbcommon vulkan-loader libGL]} $out/bin/asciiwall
  '';

  meta = {
    description = "Animated ASCII wallpaper daemon for macOS and wlr-layer-shell compositors";
    homepage = "https://github.com/dungz3us/asciiwall";
    license = with lib.licenses; [mit asl20];
    maintainers = with lib.maintainers; [DivitMittal];
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
    mainProgram = "asciiwall";
  };
})
