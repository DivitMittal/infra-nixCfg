{
  pkgs,
  lib,
  ...
}: {
  # tuxedo isn't in nixpkgs 26.05 (used on Intel Macs)
  home.packages = lib.optional (pkgs ? tuxedo) pkgs.tuxedo;
}
