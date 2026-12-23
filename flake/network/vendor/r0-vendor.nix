{
  inputs,
  lib,
  ...
}: {
  # Declarative tcapi config for R0 while it runs the unlocked EcoNet vendor
  # firmware (hosts/vendor/R0). The OpenWrt config (openwrt-r0.nix) is a
  # separate LAN-only target for the slave bank and does not apply here.
  #
  #   nix run .#r0-vendor            # diff: read live values, show drift
  #   nix run .#r0-vendor -- show    # print live values of managed keys
  #   nix run .#r0-vendor -- apply   # set drift, tcapi commit + save, verify
  #   nix run .#r0-vendor -- hook    # (re)start the WAN MAC watchdog (after every reboot)
  #   nix run .#r0-vendor -- hook-status
  #
  # Needs en23 at 192.168.1.100/24 and Samba enabled on R0. Samba login
  # defaults to admin/1234; override with R0_SMB_USER / R0_SMB_PASS.
  #
  # Secrets: secrets/network/R0-vendor.age in infra-nixCfg-secrets, optional.
  # It decrypts to JSON with the same node shape as hosts/vendor/R0, e.g.
  #
  #   {
  #     "Wan_PVC0_Entry0":    { "USERNAME": "...", "PASSWORD": "..." },
  #     "WLan_Entry0":        { "WPAPSK": "..." },
  #     "WLan11ac_Entry0":    { "WPAPSK": "..." },
  #     "Account_Entry0":     { "web_passwd": "..." },
  #     "Account_TelnetEntry":{ "telnet_passwd": "..." },
  #     "_smb":               { "user": "...", "password": "..." },
  #     "_wan":               { "ppp_mac": "...", "voice_mac": "..." },
  #     "_dhcp":              { "<mac>": "<reserved ip>" }
  #   }
  #
  # Without it, credentials stay whatever they are on the device. Drift
  # output masks secret values.
  perSystem = {pkgs, ...}: let
    config = pkgs.writeText "r0-vendor.json" (builtins.toJSON (import ../../../hosts/vendor/R0));
    python = pkgs.python3.withPackages (ps: [ps.pysmb]);
    secret = inputs.infra-nixCfg-secrets + "/secrets/network/R0-vendor.age";
    hasSecret = builtins.pathExists secret;
    command = pkgs.writeShellScript "r0-vendor" ''
      set -eu
      ${lib.optionalString hasSecret ''
        age_identity="''${HOME}/.ssh/agenix/id_mlkem"
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        (umask 077; ${pkgs.age}/bin/age --decrypt -i "$age_identity" ${secret} > "$tmp/secrets.json")
        set -- "$@" --secrets "$tmp/secrets.json"
      ''}
      ${python}/bin/python ${../../../hosts/vendor/R0/r0_vendor.py} --config ${config} --hook-script ${../../../hosts/vendor/R0/wan-mac-hook.sh} "$@"
    '';
  in {
    packages."r0-vendor-config" = config;
    apps."r0-vendor" = {
      type = "app";
      program = toString command;
    };
  };
}
