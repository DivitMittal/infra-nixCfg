{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  sqlite,
}:
rustPlatform.buildRustPackage {
  pname = "cade";
  version = "0.1.3";

  src = fetchFromGitHub {
    owner = "manic-systems";
    repo = "cade";
    rev = "21c2c4186b42906e7584a29f7a17fdcfda7220be";
    hash = "sha256-7ZBsJljIPTFfXdLjkMJoKtnPq3L0eOS/suou37wE0Bo=";
  };

  cargoHash = "sha256-pnKpa5y9s/wazRm1wm2DOriaiu8pwNeZoJZJMqUMXSc=";

  nativeBuildInputs = [pkg-config];
  buildInputs = [sqlite];

  meta = {
    description = "An intelligent, cascading environment manager";
    homepage = "https://github.com/manic-systems/cade";
    license = lib.licenses.eupl12;
    mainProgram = "cade";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
}
