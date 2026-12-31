{inputs, ...}: let
  mkTofuApp = import ./_mkTofuApp.nix;
in {
  perSystem = {pkgs, ...}:
    mkTofuApp {
      inherit inputs pkgs;
      name = "tailscale-personal";
      modules = [../../network/tailscale/personal.nix];
      script = ../../network/tailscale/manage.py;
      lockFile = ../../network/tailscale/.terraform.lock.hcl;
      checkName = "tailscale-operations";
      checkDir = ../../network/tailscale;
    };
}
