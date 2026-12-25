{inputs, ...}: let
  mkTofuApp = import ./_mkTofuApp.nix;
in {
  perSystem = {pkgs, ...}:
    mkTofuApp {
      inherit inputs pkgs;
      name = "home-assistant-tf";
      packageName = "home-assistant-tf";
      modules = [../../network/home-assistant];
      script = ../../network/home-assistant/manage.py;
      lockFile = ../../network/home-assistant/.terraform.lock.hcl;
      secretsRoot = inputs.infra-nixCfg-secrets + "/secrets";
      checkName = "home-assistant-operations";
      checkDir = ../../network/home-assistant;
    };
}
