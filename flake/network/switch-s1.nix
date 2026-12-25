{
  inputs,
  self,
  ...
}: let
  mkTofuApp = import ./_mkTofuApp.nix;
in {
  perSystem = {pkgs, ...}: let
    # Forked TP-Link Easy Smart provider. The pinned branch includes upstream
    # PR #9's session-cookie fix plus a switch-wide 802.1Q mode resource used by
    # S1. Keep the source address as lucavb/tplink-easysmart to preserve
    # provider-state compatibility; only the Nix build source comes from the
    # fork. Replace this override with an upstream release once both fixes ship.
    # Fork: https://github.com/DivitMittal/terraform-provider-tplink-easysmart/tree/feat/vlan-8021q-mode
    tplinkProvider = pkgs.buildGoModule {
      pname = "terraform-provider-tplink-easysmart";
      version = "0.3.0-unstable-2026-08-09";
      src = pkgs.fetchFromGitHub {
        owner = "DivitMittal";
        repo = "terraform-provider-tplink-easysmart";
        rev = "148f15509c5d1545039deb48a9079e99270da4b9";
        hash = "sha256-IIaM+T8Kl4PJOzNSbTVL8iXoqQXwd8aYo6/Uj2rUAD8=";
      };
      vendorHash = "sha256-n1Mibw4hNQ58GanBCNPo4NgKlTOqEnAef9bKhYKCYC0=";
    };

    # OpenTofu CLI config pointing at the patched provider binary. dev_overrides
    # loads it directly, so no `tofu init` (and no registry/lock) is needed.
    tplinkCliConfig = pkgs.writeText "tplink-dev.tfrc" ''
      provider_installation {
        dev_overrides {
          "registry.terraform.io/lucavb/tplink-easysmart" = "${tplinkProvider}/bin"
        }
        direct {}
      }
    '';

    stack = mkTofuApp {
      inherit inputs pkgs;
      name = "switch-S1";
      modules = [self.switchConfigurations.S1];
      script = ../../network/switch-S1/manage.py;
      secretsRoot = inputs.infra-nixCfg-secrets + "/secrets";
      extraEnv = {
        TOFU_CLI_CONFIG = tplinkCliConfig;
      };
    };
  in {
    packages =
      stack.packages
      // {
        tplink-easysmart-provider = tplinkProvider;
      };
    inherit (stack) apps;
  };
}
