{
  pkgs,
  lib,
  inputs,
  config,
  hostPlatform,
  ...
}: let
  inherit (lib) mkIf;
  sources = pkgs.callPackage ../../../../pkgs/_sources/generated.nix {};
in {
  programs.fish.functions = mkIf (config.programs.yazi.enable && config.programs.fish.enable) {
    y = {
      body = ''
        set tmp (mktemp -t "yazi-cwd.XXXXX")
        yazi $argv --cwd-file="$tmp"
        if set cwd (env cat -- "$tmp"); and [ -n "$cwd" ]; and [ "$cwd" != "$PWD" ]
          builtin cd -- "$cwd"
        end
        rm -f -- "$tmp"
      '';
    };
  };

  programs.yazi = let
    getPlugin = src: pluginName: {${pluginName} = src + "/${pluginName}.yazi";};
  in {
    enable = true;
    package =
      if hostPlatform.system == "x86_64-darwin"
      then pkgs.yazi
      else
        inputs.yazi.packages.${hostPlatform.system}.yazi.override {
          # Inherit optional tools (zoxide, fzf, rg, fd, ffmpeg, magick, etc.) from PATH
          # rather than prefixing upstream's bundled copies; keeps only `file`.
          runtimeDeps = _: [];
        };

    enableFishIntegration = false;
    enableZshIntegration = false;
    enableBashIntegration = false;
    enableNushellIntegration = false;
    shellWrapperName = "y";

    initLua = ./init.lua;
    settings = import ./_yazi.nix {inherit pkgs lib config hostPlatform;};
    keymap = import ./_keymap.nix;
    theme = {
      flavor = {
        dark = "dracula";
      };
    };
    flavors = getPlugin sources.yazi-flavors.src "dracula";
    plugins = let
      getOfficialPlugin = getPlugin inputs.yazi-plugins;
    in
      lib.attrsets.mergeAttrsList [
        (getOfficialPlugin "git")
        (getOfficialPlugin "smart-enter")
        (getOfficialPlugin "full-border")
        (getOfficialPlugin "diff")
        (getOfficialPlugin "chmod")
        (getOfficialPlugin "smart-filter")
        (getOfficialPlugin "mount")
        (getOfficialPlugin "toggle-pane")
        (getOfficialPlugin "piper")
        {
          ouch = sources.yazi-ouch.src;
        }
      ];
  };
}
