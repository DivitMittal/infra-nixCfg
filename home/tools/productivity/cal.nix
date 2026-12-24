{
  config,
  pkgs,
  lib,
  ...
}: let
  deferCli = config.infra.lazyPackages.cli;
in {
  home.packages = lib.optionals (!deferCli) [
    #pkgs.calcurse
    pkgs.gcalcli
    #pkgs.calcure
  ];

  programs.deferredApps.cliPackages = lib.optionals deferCli [pkgs.gcalcli];
}
