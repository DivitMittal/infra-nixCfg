{
  pkgs,
  inputs,
  ...
}: let
  inherit (inputs) hammerspoon-nix;
in {
  imports = [hammerspoon-nix.homeManagerModules.default];

  programs.hammerspoon = {
    enable = true;
    package = pkgs.brewCasks.hammerspoon;

    # Upstream prefs.lua shows the menu bar icon on every reload; hide it.
    configPath = pkgs.runCommand "hammerspoon-cfg" {} ''
      cp -r ${hammerspoon-nix + "/myCfg"} $out
      chmod -R u+w $out
      substituteInPlace $out/prefs.lua \
        --replace-fail 'hs.menuIcon(true)' 'hs.menuIcon(false)'
    '';
  };
}
