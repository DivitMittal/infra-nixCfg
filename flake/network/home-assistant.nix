{inputs, ...}: {
  perSystem = {pkgs, ...}: let
    configuration = inputs.terranix.lib.terranixConfiguration {
      # Pass pkgs (26.05-darwin on L1) rather than system: terranix's own
      # nixpkgs follows unstable, which no longer evaluates on x86_64-darwin.
      inherit pkgs;
      modules = [../../network/home-assistant];
    };
    command = pkgs.writeShellApplication {
      name = "home-assistant-tf";
      runtimeInputs = [pkgs.opentofu pkgs.python3 pkgs.rage];
      text = ''
        export HA_TF_CONFIG=${configuration}
        export HA_TF_LOCK=${../../network/home-assistant/.terraform.lock.hcl}
        export HA_SECRETS_ROOT=${inputs.infra-nixCfg-secrets}/secrets
        exec python3 ${../../network/home-assistant/manage.py} "$@"
      '';
    };
  in {
    packages.home-assistant-tf = configuration;
    checks.home-assistant-operations =
      pkgs.runCommand "home-assistant-operations" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        cp -r ${../../network/home-assistant} home-assistant
        chmod -R u+w home-assistant
        python3 -m unittest discover -s home-assistant -p 'test_*.py'
        touch "$out"
      '';
    apps.home-assistant-tf = {
      type = "app";
      program = "${command}/bin/home-assistant-tf";
    };
  };
}
