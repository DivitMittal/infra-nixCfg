## TLTR-userspace on Windows: F16 Window mode (Komorebi default) and Hyper
## launchers (Firefox + Rex Desktop), deployed by that flake's own nix-win
## module. It also installs AutoHotkey v2 and Komorebi from scoop's extras bucket.
{
  config,
  inputs,
  lib,
  ...
}: {
  imports = [inputs.TLTR-userspace.winModules.default];
  programs.tltr-userspace = {
    enable = true;
    lanMouseEdges = lib.optionals config.windot.lanMouse.enable (
      config.shared.lanMouse.edgesFor config.windot.lanMouse.hostName
    );
  };
}
