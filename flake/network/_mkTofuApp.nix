# Shared flake-parts helper for Terranix + OpenTofu apps.
# Leading underscore keeps import-tree from loading it as a flake-parts module.
{
  inputs,
  pkgs,
  name,
  modules,
  script,
  packageName ? "${name}-tf",
  lockFile ? null,
  secretsRoot ? null,
  extraEnv ? {},
  extraRuntimeInputs ? [],
  checkName ? null,
  checkDir ? null,
}: let
  inherit (pkgs) lib;
  configuration = inputs.terranix.lib.terranixConfiguration {
    # Pass perSystem's pkgs (nixpkgs-2605 on x86_64-darwin) rather than system:
    # terranix's own nixpkgs follows unstable, which dropped x86_64-darwin.
    inherit pkgs modules;
  };
  envExports = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (k: v: "export ${k}=${lib.escapeShellArg (toString v)}") (
      {
        TOFU_TF_CONFIG = configuration;
      }
      // lib.optionalAttrs (lockFile != null) {TOFU_TF_LOCK = lockFile;}
      // lib.optionalAttrs (secretsRoot != null) {TOFU_SECRETS_ROOT = secretsRoot;}
      // extraEnv
    )
  );
  command = pkgs.writeShellApplication {
    inherit name;
    runtimeInputs = [pkgs.opentofu pkgs.python3 pkgs.age] ++ extraRuntimeInputs;
    text = ''
      ${envExports}
      exec python3 ${script} "$@"
    '';
  };
in {
  packages.${packageName} = configuration;
  apps.${name} = {
    type = "app";
    program = "${command}/bin/${name}";
  };
  checks = lib.optionalAttrs (checkName != null && checkDir != null) (let
    checkSource = lib.fileset.toSource {
      root = ../../network;
      fileset = lib.fileset.unions [../../network/_common checkDir];
    };
    checkSubdir = baseNameOf (toString checkDir);
  in {
    ${checkName} =
      pkgs.runCommand checkName {
        nativeBuildInputs = [pkgs.python3];
      } ''
        cp -r ${checkSource} network
        chmod -R u+w network
        python3 -m unittest discover -s network/${checkSubdir} -p 'test_*.py'
        touch "$out"
      '';
  });
}
