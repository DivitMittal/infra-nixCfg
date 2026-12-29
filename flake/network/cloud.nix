# Commissions the cloud VPSes declared in hosts/cloud (see hosts/README.md).
{
  inputs,
  lib,
  self,
  ...
}: let
  mkTofuApp = import ./_mkTofuApp.nix;
in {
  perSystem = {pkgs, ...}: let
    # OpenTofu CLI config pointing at the nixpkgs provider build, so flake.lock
    # pins it and no `tofu init` (or registry lock file) is needed.
    mkCliConfig = source: provider: let
      inherit (pkgs.stdenv.hostPlatform.go) GOOS GOARCH;
    in
      pkgs.writeText "cloud.tfrc" ''
        provider_installation {
          dev_overrides {
            "${source}" = "${provider}/libexec/terraform-providers/${provider.provider-source-address}/${provider.version}/${GOOS}_${GOARCH}"
          }
          direct {}
        }
      '';

    mkCloudApp = host: cliConfig: extra:
      mkTofuApp ({
          inherit inputs pkgs;
          name = "cloud-${host}";
          modules = [self.cloudConfigurations.${host}];
          script = ../../network/cloud/manage.py;
          secretsRoot = inputs.secrets + "/secrets";
          extraEnv = {
            CLOUD_HOST = host;
            TOFU_CLI_CONFIG = cliConfig;
          };
        }
        // extra);
    stacks = [
      (mkCloudApp "VPS0" (mkCliConfig "oracle/oci" pkgs.terraform-providers.oracle_oci) {
        checkName = "cloud-operations";
        checkDir = ../../network/cloud;
      })
      (mkCloudApp "VPS1" (mkCliConfig "ovh/ovh" pkgs.terraform-providers.ovh_ovh) {})
    ];
  in {
    packages = lib.mergeAttrsList (map (stack: stack.packages) stacks);
    apps = lib.mergeAttrsList (map (stack: stack.apps) stacks);
    checks = lib.mergeAttrsList (map (stack: stack.checks) stacks);
  };
}
