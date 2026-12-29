{
  inputs,
  lib,
  ...
}: {
  imports = [
    inputs.ai-nixCfg.homeManagerConfigurations.Cfg
    inputs.term-nixCfg.homeManagerConfigurations.tty
    ./cliproxyapi.nix
  ];

  # Keep zellij config in term-nixCfg intact, but disable it here to avoid building it.
  programs.zellij.enable = lib.mkForce false;
}
