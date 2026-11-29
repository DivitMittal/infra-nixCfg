{inputs, ...}: {
  perSystem = {pkgs, ...}: let
    configuration = inputs.terranix.lib.terranixConfiguration {
      inherit pkgs;
      modules = [../../network/cachix/personal.nix];
    };
    command = pkgs.writeShellApplication {
      name = "cachix-personal";
      runtimeInputs = [pkgs.opentofu pkgs.python3 pkgs.rage];
      text = ''
        export CACHIX_TF_CONFIG=${configuration}
        export CACHIX_TF_LOCK=${../../network/cachix/.terraform.lock.hcl}
        exec python3 ${../../network/cachix/manage.py} "$@"
      '';
    };
  in {
    packages.cachix-personal-tf = configuration;
    apps.cachix-personal = {
      type = "app";
      program = "${command}/bin/cachix-personal";
    };
  };
}
