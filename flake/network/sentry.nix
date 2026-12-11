{inputs, ...}: {
  perSystem = {pkgs, ...}: let
    configuration = inputs.terranix.lib.terranixConfiguration {
      inherit pkgs;
      modules = [../../network/sentry/personal.nix];
    };
    command = pkgs.writeShellApplication {
      name = "sentry-personal";
      runtimeInputs = [pkgs.opentofu pkgs.python3 pkgs.age];
      text = ''
        export SENTRY_TF_CONFIG=${configuration}
        export SENTRY_TF_LOCK=${../../network/sentry/.terraform.lock.hcl}
        exec python3 ${../../network/sentry/manage.py} "$@"
      '';
    };
  in {
    packages.sentry-personal-tf = configuration;
    checks.sentry-operations =
      pkgs.runCommand "sentry-operations" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        cp -r ${../../network/sentry} sentry
        chmod -R u+w sentry
        python3 -m unittest discover -s sentry -p 'test_*.py'
        touch "$out"
      '';
    apps.sentry-personal = {
      type = "app";
      program = "${command}/bin/sentry-personal";
    };
  };
}
