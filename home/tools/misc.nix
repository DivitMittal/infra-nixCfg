{
  pkgs,
  lib,
  ...
}: {
  home.packages = lib.attrsets.attrValues {
    inherit
      (pkgs)
      ttyper
      ;

    # inherit
    #   (pkgs.customDarwin)
    #   cliclick-bin
    #   ;
  };
}