{inputs, ...}: {
  perSystem = {pkgs, ...}: let
    configuration = inputs.terranix.lib.terranixConfiguration {
      inherit pkgs;
      modules = [../../network/datadog/personal.nix];
    };
    command = pkgs.writeShellApplication {
      name = "datadog-personal";
      runtimeInputs = [pkgs.opentofu pkgs.python3 pkgs.age];
      text = ''
        export DATADOG_TF_CONFIG=${configuration}
        export DATADOG_TF_LOCK=${../../network/datadog/.terraform.lock.hcl}
        exec python3 ${../../network/datadog/manage.py} "$@"
      '';
    };
  in {
    packages.datadog-personal-tf = configuration;
    checks.datadog-operations =
      pkgs.runCommand "datadog-operations" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        cp -r ${../../network/datadog} datadog
        chmod -R u+w datadog
        python3 -m unittest discover -s datadog -p 'test_*.py'
        touch "$out"
      '';
    apps.datadog-personal = {
      type = "app";
      program = "${command}/bin/datadog-personal";
    };
  };
}
