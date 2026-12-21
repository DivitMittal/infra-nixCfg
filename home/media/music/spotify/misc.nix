{
  config,
  lib,
  pkgs,
  ...
}: let
  deferCli = config.infra.lazyPackages.cli;
in {
  home.packages = [
    (
      if deferCli
      then lib.custom.mkUvxBin "spotdl" "spotdl"
      else pkgs.stable.spotdl
    )
  ];
}
