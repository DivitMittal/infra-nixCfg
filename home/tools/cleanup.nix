{
  config,
  pkgs,
  lib,
  hostPlatform,
  ...
}: let
  deferCli = config.infra.lazyPackages.cli;
  cleanupClis = [
    pkgs.kondo
    pkgs.czkawka-full
  ];
in {
  home.packages =
    lib.optionals (!deferCli) cleanupClis
    ++ lib.lists.optionals hostPlatform.isDarwin (lib.attrsets.attrValues {
      mole = lib.custom.mkZbxBin "mole";
      mac-cleanup = lib.custom.mkUvxBin "mac-cleanup" "mac-cleanup";
    });

  programs.deferredApps.cliPackages = lib.optionals deferCli cleanupClis;
}
