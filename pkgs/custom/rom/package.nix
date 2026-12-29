{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage {
  pname = "rom";
  version = "0.6.1";

  src = fetchFromGitHub {
    owner = "manic-systems";
    repo = "rom";
    rev = "243f994c06a760e1efdbed632306c7ea5e82c212";
    hash = "sha256-KRYqHqIOlfcpkxDTQJT7FDlmNpucexRlgWF24AvajuI=";
  };

  cargoHash = "sha256-XcFgDZQQGY9HMGEf6K8RSEOS5bRcjo4wdWIrlbMOhtw=";

  meta = {
    description = "Visual build output monitor for Nix";
    homepage = "https://github.com/manic-systems/rom";
    license = lib.licenses.eupl12;
    mainProgram = "rom";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
}
