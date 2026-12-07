{
  hostPlatform,
  inputs,
  lib,
  ...
}: {
  imports = [
    inputs.ai-nixCfg.homeManagerConfigurations.Cfg
    inputs.term-nixCfg.homeManagerConfigurations.tty
    ./cliproxyapi.nix
  ];

  services.kolu.enable = lib.mkIf (hostPlatform.isDarwin && hostPlatform.isx86_64) (lib.mkForce false);
}
