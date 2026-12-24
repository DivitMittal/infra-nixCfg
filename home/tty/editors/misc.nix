{
  config,
  pkgs,
  lib,
  ...
}: let
  hasNvim = (config.programs.nvchad.enable or false) || config.programs.neovim.enable;
in {
  home.sessionVariables.EDITOR = lib.mkDefault (
    if hasNvim
    then "nvim"
    else "vim"
  );

  home.shellAliases = {
    ed = "${pkgs.ed}/bin/ed -v -p ':'";
  };

  home.packages = lib.attrsets.attrValues {
    inherit
      (pkgs)
      sd # sed alternative
      ;
  };
}
