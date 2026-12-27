{
  config,
  pkgs,
  lib,
  hostPlatform,
  inputs,
  ...
}: let
  inherit (inputs) TLTR-userspace;
  smcBin = lib.getExe pkgs.customDarwin.smc;
in {
  imports = [TLTR-userspace.homeManagerModules.darwin];

  programs.hammerspoon = {
    enable = true;
    package = pkgs.brewCasks.hammerspoon;
    lanMouseEdges = config.shared.lanMouse.edgesFor config.hostSpec.hostName;

    # Upstream prefs.lua shows the menu bar icon on every reload; hide it.
    # Also bundle local Lua replacements for Spaceman (all Macs) and Hot (Intel,
    # via the fast C `smc` CLI rather than Go `iSMC`).
    configPath = pkgs.runCommand "hammerspoon-cfg" {} ''
      cp -r ${TLTR-userspace.configs.hammerspoon} $out
      chmod -R u+w $out
      substituteInPlace $out/prefs.lua \
        --replace-fail 'hs.menuIcon(true)' 'hs.menuIcon(false)'

      cp ${./hammerspoon/spaceman.lua} $out/spaceman.lua
      printf '\nrequire "spaceman"\n' >> $out/init.lua

      ${lib.optionalString hostPlatform.isx86_64 ''
        substitute ${./hammerspoon/thermals.lua} $out/thermals.lua \
          --replace-fail '@smcBin@' '${smcBin}'
        printf 'require "thermals"\n' >> $out/init.lua
      ''}
    '';
  };
}
