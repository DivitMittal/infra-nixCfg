_: {
  # `nix build .#pkgs-sources` downloads everything pkgs/nvfetcher.toml tracks,
  # so a dead URL or a wrong hash fails here instead of during a rebuild.
  perSystem = {
    lib,
    pkgs,
    ...
  }: let
    sources = lib.filterAttrs (_: lib.isAttrs) (import ../../pkgs/_sources/generated.nix {
      inherit (pkgs) fetchurl fetchFromGitHub;
    });
    # nvfetcher bumps these packages' src but not their hand-written cargoHash
    # or vendorHash, so check that the dependencies still match.
    dependencies = {
      agevault = pkgs.custom.agevault.goModules;
      dmgwiz = pkgs.custom.dmgwiz.cargoDeps;
      option-analysis = pkgs.custom.option-analysis.cargoDeps;
      spotify-player = pkgs.custom.spotify-player.cargoDeps;
    };
  in {
    packages.pkgs-sources = pkgs.linkFarm "pkgs-sources" (
      lib.mapAttrs (_: source: source.src) sources
      // lib.mapAttrs' (name: lib.nameValuePair "${name}-dependencies") dependencies
    );
  };
}
