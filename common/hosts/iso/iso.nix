{
  inputs,
  modulesPath,
  lib,
  ...
}: let
  inherit (lib) mkDefault;
in {
  imports = [
    (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")
  ];

  isoImage = {
    # mkDefault: the Asahi installer module sets its own level for as-iso.
    squashfsCompression = mkDefault "zstd";
    makeEfiBootable = mkDefault true;
    makeUsbBootable = mkDefault true;
  };

  # Console root password: random, kept in infra-nixCfg-secrets
  # (users/installer-root.age; hash in users/installer-root-hash.nix).
  users.users.root = {
    initialPassword = lib.mkForce null;
    initialHashedPassword = lib.mkForce null;
    hashedPassword = lib.mkForce (import (inputs.infra-nixCfg-secrets + "/secrets/users/installer-root-hash.nix"));
  };
}
