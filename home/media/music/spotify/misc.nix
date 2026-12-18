{
  lib,
  pkgs,
  ...
}: {
  home.packages = lib.attrsets.attrValues {
    spotdl =
      if pkgs.stdenv.hostPlatform.system == "x86_64-darwin"
      then lib.custom.mkUvxBin "spotdl" "spotdl"
      else pkgs.stable.spotdl;
  };
}
