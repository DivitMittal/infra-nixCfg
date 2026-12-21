{
  pkgs ? import <nixpkgs> {},
}: let
  fixture = ./fixtures/aqua-jq.json;
  jq = (import ../lib/aqua.nix {inherit pkgs;}).mkAquaBin fixture;
  unsupported =
    (import ../lib/aqua.nix {
      pkgs = pkgs // {stdenv = {hostPlatform.system = "unsupported-system";};};
    }).mkAquaBin
    fixture;
in
  assert jq.version == "1.8.1";
  assert jq.meta.mainProgram == "jq";
  assert builtins.length jq.meta.platforms == 4;
  assert !(builtins.tryEval unsupported).success;
    pkgs.runCommand "aqua-jq-smoke" {} ''
      test "$(${jq}/bin/jq --version)" = jq-1.8.1
      touch "$out"
    ''
