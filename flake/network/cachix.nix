{inputs, ...}: let
  mkTofuApp = import ./_mkTofuApp.nix;
in {
  perSystem = {pkgs, ...}:
    mkTofuApp {
      inherit inputs pkgs;
      name = "cachix-personal";
      modules = [../../network/cachix/personal.nix];
      script = ../../network/cachix/manage.py;
      lockFile = ../../network/cachix/.terraform.lock.hcl;
    };
}
