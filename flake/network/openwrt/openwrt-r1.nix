{
  inputs,
  self,
  ...
}: {
  # Declarative nuci deploy for R1, the OpenWrt/ImmortalWrt guest VM that
  # hosts/nixos/T1/router-vm.nix boots on T1 (uci.writeUci + a
  # `nuci deploy` app), with one app per WAN
  # mode (hosts/openwrt/R1/modules/network.nix): `r1-router` for DMZ
  # behind R0, `r1-router-pppoe` for two PPPoE lines with R0 bridged.
  #
  # This app is deliberately image-flavor-agnostic: the same UCI JSON
  # deploys onto either `openwrt-r1-router` or `immortalwrt-r1-router`
  # (flake/network/openwrt/openwrt-images.nix's imagebuilder outputs) — the split there is
  # imagebuilder = minimal bootable base + baked packages, nuci (here) = all
  # ongoing declarative config, same explanation as hosts/README.md.
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    uci = pkgs.callPackage "${inputs.openwrt-nix}/nix" {};
    mkRouter = wanMode:
      uci.writeUci (self.openwrtConfigurations.R1 {inherit inputs wanMode;});
    dmzRouter = mkRouter "dmz";
    pppoeRouter = mkRouter "pppoe";

    # Router root password (generated, not a human-chosen one).
    r1Secret = inputs.infra-nixCfg-secrets + "/secrets/network/R1.age";

    # Real per-line PPPoE username+password, one two-line ("username\n
    # password") secret file per line: a real external secret we can't generate, decrypted
    # here at deploy time and injected onto R1 over SSH; it never touches
    # the Nix store or the declarative UCI JSON (which only ever contains
    # the CHANGEME placeholders from hosts/openwrt/R1/modules/network.nix).
    # Neither secret exists yet in infra-nixCfg-secrets — create both
    # (secrets/network/R1-wan1.age, secrets/network/R1-wan2.age) before
    # the first real deploy.
    r1Wan1Secret = inputs.infra-nixCfg-secrets + "/secrets/network/R1-wan1.age";
    r1Wan2Secret = inputs.infra-nixCfg-secrets + "/secrets/network/R1-wan2.age";

    # One-time wgcf-generated WireGuard profile (secrets/network/R1-warp-profile.age
    # in infra-nixCfg-secrets). Optional: if not yet created, deploy proceeds without
    # it — 70-warp will log a soft skip and the interface remains unconfigured.
    r1WarpProfileSecret = inputs.infra-nixCfg-secrets + "/secrets/network/R1-warp-profile.age";

    nuci = "${uci.nuci}/bin/nuci";
    mkCommand = {
      router,
      withPppoe,
    }:
      pkgs.writeShellScript "openwrt-r1-router-deploy" ''
        set -eu

        if [ "$#" -eq 0 ]; then
          exec ${router.command}
        fi

        target="$1"
        mode="''${2:-deploy}"
        ssh=${pkgs.openssh}/bin/ssh

        # nuci's deploy transport hardcodes IdentitiesOnly=yes; without an
        # explicit -i it then refuses to fall back to agent-offered keys, so
        # we must point it at the deploy key file directly.
        deploy_identity="''${OPENWRT_SSH_IDENTITY:-''${HOME}/.ssh/github/id_ed25519}"
        [ -f "$deploy_identity" ] || {
          echo "missing SSH deploy identity at $deploy_identity (override with OPENWRT_SSH_IDENTITY)" >&2
          exit 1
        }
        # Same key for the follow-up steps, so they work without an agent.
        ssh_opts=(
          -o StrictHostKeyChecking=no
          -o BatchMode=yes
          -o UserKnownHostsFile=/dev/null
          -o IdentitiesOnly=yes
          -i "$deploy_identity"
        )

        set_root_password() {
          local identity password
          identity="''${HOME}/.ssh/agenix/id_mlkem"
          [ -f "$identity" ] || {
            echo "missing agenix identity at $identity" >&2
            exit 1
          }
          password="$(${pkgs.age}/bin/age --decrypt -i "$identity" ${r1Secret})"
          printf '%s\n%s\n' "$password" "$password" \
            | "$ssh" "''${ssh_opts[@]}" "$target" passwd root
        }

        set_wan_credentials() {
          local identity
          identity="''${HOME}/.ssh/agenix/id_mlkem"
          [ -f "$identity" ] || {
            echo "missing agenix identity at $identity" >&2
            exit 1
          }
          ${pkgs.age}/bin/age --decrypt -i "$identity" ${r1Wan1Secret} \
            | "$ssh" "''${ssh_opts[@]}" "$target" 'umask 077 && cat > /etc/nuci/wan1-credentials'
          ${pkgs.age}/bin/age --decrypt -i "$identity" ${r1Wan2Secret} \
            | "$ssh" "''${ssh_opts[@]}" "$target" 'umask 077 && cat > /etc/nuci/wan2-credentials'
        }

        set_warp_profile() {
          local identity
          identity="''${HOME}/.ssh/agenix/id_mlkem"
          [ -f "$identity" ] || {
            echo "missing agenix identity at $identity (WARP profile deploy skipped)" >&2
            return 0
          }
          if [ -f "${r1WarpProfileSecret}" ]; then
            ${pkgs.age}/bin/age --decrypt -i "$identity" ${r1WarpProfileSecret} \
              | "$ssh" "''${ssh_opts[@]}" "$target" 'umask 077 && cat > /etc/nuci/warp-profile.conf'
          else
            echo "WARP profile secret not found at ${r1WarpProfileSecret}; deploy without it. Run wgcf register && wgcf generate, then ragenix -e secrets/network/R1-warp-profile.age" >&2
          fi
        }

        case "$mode" in
          deploy)
            ${nuci} deploy "${router.json}" --target "$target" --identity "$deploy_identity" --watchdog-timeout 60
            set_root_password
            set_warp_profile
            ${lib.optionalString withPppoe "set_wan_credentials"}
            "$ssh" "''${ssh_opts[@]}" "$target" /etc/nuci/reconcile-apk-world apply
            "$ssh" "''${ssh_opts[@]}" "$target" /etc/nuci/reconcile-services
            ;;
          --check-apk-world)
            "$ssh" "''${ssh_opts[@]}" "$target" /etc/nuci/reconcile-apk-world check
            ;;
          *)
            echo "Usage: $0 [target [--check-apk-world]]" >&2
            exit 2
            ;;
        esac
      '';
  in {
    packages = {
      "r1-router-uci" = dmzRouter.json;
      "r1-router-pppoe-uci" = pppoeRouter.json;
      "r1-router-nuci" = uci.nuci;
    };

    # `nix run .#r1-router <target>`: DMZ mode (R0 forwards to a static WAN).
    # `nix run .#r1-router-pppoe <target>`: once R0 is bridged and the
    # R1-wan{1,2}.age PPPoE secrets exist.
    apps = {
      "r1-router" = {
        type = "app";
        program = toString (mkCommand {
          router = dmzRouter;
          withPppoe = false;
        });
      };
      "r1-router-pppoe" = {
        type = "app";
        program = toString (mkCommand {
          router = pppoeRouter;
          withPppoe = true;
        });
      };
    };
  };
}
