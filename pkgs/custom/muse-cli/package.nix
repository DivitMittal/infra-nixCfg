# muse-cli: unofficial terminal client for a personal muse.ai agent
# (https://github.com/nikships/muse-cli). Python CLI from the PyPI wheel; the
# full-screen app is an OpenTUI/Bun bundle that it copies to
# ~/.cache/muse-cli/tui and `bun install`s on first launch.
{
  lib,
  python3Packages,
  fetchPypi,
  makeWrapper,
  bun,
  ...
}:
python3Packages.buildPythonApplication rec {
  pname = "muse-cli";
  version = "0.3.34";
  format = "wheel";

  src = fetchPypi {
    pname = "muse_cli";
    inherit version format;
    dist = "py3";
    python = "py3";
    hash = "sha256-scmAQ8epBxkXYpcYTYnpCrw8Sx8D3hCvO/pBy8FZYY4=";
  };

  nativeBuildInputs = [makeWrapper python3Packages.pythonRelaxDepsHook];
  # nixpkgs trails the pins slightly (protobuf 7.34 vs 7.36.2).
  pythonRelaxDeps = ["protobuf" "curl-cffi" "curl_cffi" "noiseprotocol"];

  dependencies = with python3Packages; [
    curl-cffi
    noiseprotocol
    protobuf
  ];

  # nixpkgs bun may lag one patch release behind the TUI's minimum.
  postInstall = ''
    substituteInPlace $out/${python3Packages.python.sitePackages}/muse_cli/tui.py \
      --replace-fail "MIN_BUN = (1, 3, 14)" "MIN_BUN = (1, 3, 0)"
  '';

  makeWrapperArgs = [
    # One word per element: structured attrs pass each through unsplit.
    "--suffix"
    "PATH"
    ":"
    (lib.makeBinPath [bun])
    # Updates come from Nix, not `muse-cli update`.
    "--set-default"
    "MUSE_NO_UPDATE_CHECK"
    "1"
  ];

  pythonImportsCheck = ["muse_cli"];

  meta = {
    description = "Terminal client (CLI + TUI) for your personal muse.ai agent";
    homepage = "https://github.com/nikships/muse-cli";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
    mainProgram = "muse-cli";
  };
}
