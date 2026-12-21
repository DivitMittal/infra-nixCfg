{
  config,
  lib,
  pkgs,
  ...
}: let
  deferCli = config.infra.lazyPackages.cli;
  useUvx = deferCli || pkgs.stdenv.hostPlatform.system == "x86_64-darwin";
in {
  home.packages = [
    (
      if useUvx
      then lib.custom.mkUvxBin "spotdl" "spotdl"
      else pkgs.stable.spotdl
    )
  ];
}
