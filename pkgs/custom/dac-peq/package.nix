{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  hidapi,
  jq,
}:
rustPlatform.buildRustPackage rec {
  pname = "dac-peq";
  version = "0.3.3-unstable-2026-07-09";

  src = fetchFromGitHub {
    owner = "JohnnyGuerra";
    repo = "openpeq";
    rev = "380495aaf3c37290f68880d9ff9b47333ea46f80";
    hash = "sha256-9H13RLgzpFH4+kYYoqoYrw+dV/XY8qSl4hJFw7yK6TQ=";
  };

  sourceRoot = "${src.name}/dac-peq-manager";
  cargoHash = "sha256-CYdu6ys0qIOF4u2Y2F6hVmG7cAIw2SuvJJPno2XE1B0=";

  # The identity guard reads dacs.json at runtime and fails closed. Upstream
  # resolves it from the repo layout via CARGO_MANIFEST_DIR, which is the build
  # sandbox and does not exist once installed. Ship the table and point at it.
  # Scheme 16 is 10 bands, but the CLI only lists three PIDs. The Audiocular
  # Aura is 0x3302:0x43C9 in the WalkPlay catalog and missing from this table.
  postPatch = ''
    test -f crates/dac-peq-cli/src/main.rs
    test -f src/dac_peq/data/dacs.json
    substituteInPlace crates/dac-peq-core/src/codec/safety.rs \
      --replace-fail \
      'format!("{}/../../src/dac_peq/data/dacs.json", env!("CARGO_MANIFEST_DIR"))' \
      '"${placeholder "out"}/share/dac-peq/dacs.json".to_string()'
    substituteInPlace crates/dac-peq-cli/src/main.rs \
      --replace-fail \
      'pid == 0x4307 || pid == 0x431D || pid == 0x43CC' \
      'pid == 0x4307 || pid == 0x431D || pid == 0x43CC || pid == 0x43C9'
    substituteInPlace crates/dac-peq-cli/src/main.rs \
      --replace-fail \
      'p_id == 0x4307 || p_id == 0x431D || p_id == 0x43CC' \
      'p_id == 0x4307 || p_id == 0x431D || p_id == 0x43CC || p_id == 0x43C9'
    substituteInPlace crates/dac-peq-cli/src/main.rs \
      --replace-fail \
      'p_id == 0x4307 || p_id == 0x431D || p_id == 0x43CC' \
      'p_id == 0x4307 || p_id == 0x431D || p_id == 0x43CC || p_id == 0x43C9'
    ${jq}/bin/jq '.devices += [{
      architecture: "walkplay_dsp",
      brand: "Audiocular",
      chipset: "WalkPlay CB5100 + Cirrus CS43131",
      dac_type: "hardware_dsp",
      flashable: true,
      id: "audiocular_aura",
      name: "Audiocular-Aura",
      pid: 17353,
      pid_hex: "0x43C9",
      quirks: ["walkplay_scheme16"],
      vid: 13058,
      vid_hex: "0x3302"
    }]' src/dac_peq/data/dacs.json > dacs.json.new
    mv dacs.json.new src/dac_peq/data/dacs.json
  '';

  nativeBuildInputs = [pkg-config jq];
  buildInputs = [hidapi];

  preCheck = ''
    export DAC_PEQ_TABLE="$PWD/src/dac_peq/data/dacs.json"
  '';

  postInstall = ''
    install -Dm644 src/dac_peq/data/dacs.json "$out/share/dac-peq/dacs.json"
  '';

  meta = {
    description = "WalkPlay and KTMicro hardware PEQ flasher";
    homepage = "https://github.com/JohnnyGuerra/openpeq";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [DivitMittal];
    platforms = lib.platforms.unix;
    mainProgram = "dac-peq";
  };
}
