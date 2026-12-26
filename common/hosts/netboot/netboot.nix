{
  inputs,
  config,
  lib,
  modulesPath,
  pkgs,
  ...
}: let
  # Same single identity the VPS hosts authorize (== agenix recipient pubkey).
  sshPubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHiaeSJP9C/rfe4nldhwrXjCJ3qP4qTWreR4lHMr/1BI";
in {
  imports = [
    (modulesPath + "/installer/netboot/netboot.nix")
  ];

  # Deliberately not importing common/hosts/nixos here (unlike the iso class):
  # a netboot ramdisk is fetched over PXE/TFTP into RAM on every boot, so it
  # must stay small — no desktop/GUI stack, just enough to run nixos-facter
  # and hand off to an install. common/hosts/all/users.nix creates the
  # hostSpec user but expects common/hosts/nixos/misc.nix to mark it a normal
  # user, which isn't imported here, so do that directly.
  users.users."${config.hostSpec.username}" = {
    isNormalUser = true;
    group = config.hostSpec.username;
  };
  users.groups."${config.hostSpec.username}" = {};

  system.stateVersion = "26.11";

  # Same as nixpkgs' netboot.nix, plus an explicit `symlinks`. Upstream leaves
  # that argument out, so callPackage fills it with the `symlinks` package and
  # make-initrd-ng fails to parse its JSON. Drop this once nixpkgs passes it.
  system.build.netbootRamdisk = lib.mkForce (pkgs.makeInitrdNG {
    inherit (config.boot.initrd) compressor compressorArgs;
    prepend = ["${config.system.build.initialRamdisk}/initrd"];
    symlinks = {};
    contents = [
      {
        source = config.system.build.squashfsStore;
        target = "/nix-store.squashfs";
      }
    ];
  });

  # VARIANT_ID=installer in /etc/os-release is how nixos-anywhere recognises
  # a NixOS installer and skips its kexec step. Without it, nixos-anywhere
  # tries to kexec, which fails here (its script's tar flags don't work on
  # this image) and isn't needed: this ramdisk already is an installer.
  system.nixos.variant_id = "installer";

  # fwupd here lets you check/apply UEFI firmware updates from the PXE shell
  # before (or without) installing NixOS to local disk — see hosts/README.md.
  # EspLocation isn't set: netboot has no fstab/persistent mounts, so there's
  # nothing at /boot for fwupd to auto-detect yet. Mount the target disk's ESP
  # at /boot manually first (matches T1's installed-system convention, so no
  # EspLocation override is needed once it's mounted there).
  services.fwupd.enable = true;

  environment.systemPackages = [
    pkgs.nixos-facter
    # common/hosts/all swaps in uutils-tar, which rejects the GNU flags
    # nixos-anywhere pipes extra files through (`tar -C /mnt -x`); an install
    # source needs the real thing ahead of it on PATH.
    (lib.hiPrio pkgs.gnutar)
  ];

  # nixos-anywhere (via bootstrap-remote) drives the install over SSH as root,
  # so the ramdisk must come up with sshd and the key already authorized.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
      # Post-quantum hybrid KEX only (see common/hosts/nixos/ssh-pq.nix).
      KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
        "sntrup761x25519-sha512@openssh.com"
      ];
    };
  };
  users.users.root.openssh.authorizedKeys.keys = [sshPubKey];

  # Console root password: random, kept in infra-nixCfg-secrets
  # (users/installer-root.age; hash in users/installer-root-hash.nix).
  users.users.root = {
    initialPassword = lib.mkForce null;
    initialHashedPassword = lib.mkForce null;
    hashedPassword = lib.mkForce (import (inputs.infra-nixCfg-secrets + "/secrets/users/installer-root-hash.nix"));
  };
}
