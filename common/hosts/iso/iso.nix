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
    # Level 19 trims the x86_64 ISOs well below GitHub's 2 GiB release asset cap
    # while keeping fast zstd boot decompression. mkDefault lets as-iso keep its own.
    squashfsCompression = mkDefault "zstd -Xcompression-level 19";
    makeEfiBootable = mkDefault true;
    makeUsbBootable = mkDefault true;
  };

  # Strip desktop/host-only bloat inherited from common/hosts/{all,nixos}.
  boot.binfmt.emulatedSystems = lib.mkForce [];
  stylix.enable = lib.mkForce false;
  fonts.packages = lib.mkForce [];
  programs.nix-ld.enable = lib.mkForce false;
  documentation = {
    info.enable = lib.mkForce false;
    man.enable = lib.mkForce false;
  };
  environment.extraOutputsToInstall = lib.mkForce [];

  # Console root password: random, kept in secrets
  # (users/installer-root.age; hash in users/installer-root-hash.nix).
  users.users.root = {
    initialPassword = lib.mkForce null;
    initialHashedPassword = lib.mkForce null;
    hashedPassword = lib.mkForce (import (inputs.secrets + "/secrets/users/installer-root-hash.nix"));
  };
}
