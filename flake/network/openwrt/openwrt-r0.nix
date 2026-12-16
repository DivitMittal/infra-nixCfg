{
  inputs,
  self,
  ...
}: {
  # Declarative nuci deploy for the retired first R0 unit, the GX/Titanium T2122A GPON ONT hardware
  # running the EcoNet EN7528 OpenWrt port on its slave bank
  # (hosts/openwrt/R0). GPON/PON on OpenWrt was abandoned, so R0 is now a
  # LAN-only dumb AP + switch and there is no WAN. This config is kept for
  # FUTURE use and is not currently deployed; see hosts/openwrt/R0/PROCESS.md.
  # Same shape as openwrt-r1.nix: the UCI JSON is secret-free, and the
  # secrets (root password, Wi-Fi PSK) are decrypted here at deploy time and
  # pushed over SSH, then applied by R0's reconcile hooks.
  #
  #   nix run .#r0-ont root@192.168.1.99   # first deploy, kit default address
  #   nix run .#r0-ont root@192.168.2.9    # afterwards, from the home LAN
  #
  # There is no image builder output: the image comes prebuilt from the port
  # (github.com/itsundef/unlocked-GX-Titatnium-2122A) and is already on the
  # slave bank. What is flashed, and how to get back to a vendor image, is
  # hosts/openwrt/R0/PROCESS.md. The attrset behind that doc is
  # `nix eval .#r0OntProcess`.
  flake.r0OntProcess = import ../../../hosts/openwrt/R0/process.nix;

  perSystem = {pkgs, ...}: let
    uci = pkgs.callPackage "${inputs.openwrt-nix}/nix" {};
    ont = uci.writeUci (self.openwrtConfigurations.R0 {inherit inputs;});

    secret = name: inputs.infra-nixCfg-secrets + "/secrets/network/${name}";
    rootSecret = secret "R0.age";
    wifiPskSecret = secret "R0-wifi-psk.age";

    nuci = "${uci.nuci}/bin/nuci";
    age = "${pkgs.age}/bin/age";
    command = pkgs.writeShellScript "openwrt-r0-ont-deploy" ''
      set -eu

      if [ "$#" -eq 0 ]; then
        exec ${ont.command}
      fi

      target="$1"
      mode="''${2:-deploy}"
      ssh=${pkgs.openssh}/bin/ssh

      # nuci's deploy transport hardcodes IdentitiesOnly=yes, so point it
      # (and the follow-up steps) at the deploy key directly.
      deploy_identity="''${OPENWRT_SSH_IDENTITY:-''${HOME}/.ssh/github/id_ed25519}"
      [ -f "$deploy_identity" ] || {
        echo "missing SSH deploy identity at $deploy_identity (override with OPENWRT_SSH_IDENTITY)" >&2
        exit 1
      }
      ssh_opts=(
        -o StrictHostKeyChecking=no
        -o BatchMode=yes
        -o UserKnownHostsFile=/dev/null
        -o IdentitiesOnly=yes
        -i "$deploy_identity"
      )

      age_identity="''${HOME}/.ssh/agenix/id_mlkem"
      [ -f "$age_identity" ] || {
        echo "missing agenix identity at $age_identity" >&2
        exit 1
      }

      # push <secret> <remote path>: decrypt locally, write root-only on R0.
      # A secret that doesn't exist yet is skipped, so a first deploy works
      # before every .age file has been created.
      push() {
        if [ -f "$1" ]; then
          ${age} --decrypt -i "$age_identity" "$1" \
            | "$ssh" "''${ssh_opts[@]}" "$target" "umask 077 && cat > $2"
        else
          echo "skipping $2: $1 not found (create it with ragenix in infra-nixCfg-secrets)" >&2
        fi
      }

      set_root_password() {
        if [ -f ${rootSecret} ]; then
          password="$(${age} --decrypt -i "$age_identity" ${rootSecret})"
          printf '%s\n%s\n' "$password" "$password" \
            | "$ssh" "''${ssh_opts[@]}" "$target" passwd root
        else
          echo "R0.age not found; root keeps its current (kit: empty) password" >&2
        fi
      }

      case "$mode" in
        deploy)
          ${nuci} deploy "${ont.json}" --target "$target" --identity "$deploy_identity" --watchdog-timeout 90
          set_root_password
          push ${wifiPskSecret} /etc/nuci/wifi-psk
          "$ssh" "''${ssh_opts[@]}" "$target" /etc/nuci/reconcile-services
          ;;
        --diff)
          ${nuci} diff "${ont.json}" --target "$target" --identity "$deploy_identity"
          ;;
        *)
          echo "Usage: $0 [target [--diff]]" >&2
          exit 2
          ;;
      esac
    '';
  in {
    packages."r0-ont-uci" = ont.json;

    apps."r0-ont" = {
      type = "app";
      program = toString command;
    };
  };
}
