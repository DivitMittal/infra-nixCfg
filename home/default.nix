{
  mkCfg,
  inputs,
  ...
}: {
  imports = [inputs.home-manager.flakeModules.home-manager];

  flake.homeConfigurations = import ./configurations.nix {
    inherit mkCfg;
    profiles = import ./profiles.nix {inherit (inputs) import-tree;};
  };
}
