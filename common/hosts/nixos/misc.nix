{
  lib,
  config,
  hostPlatform,
  options,
  pkgs,
  ...
}: let
  inherit (lib) mkDefault;
in {
  programs.nix-ld.enable = true;

  # Installer media supply their own mkDefault (1000). Keep this fallback
  # below that but above the option declaration's default (1500).
  system.stateVersion = lib.mkOverride 1100 "26.11";

  # Enable building aarch64 packages for nix-on-droid deployment
  # Uses QEMU user-mode emulation via binfmt_misc
  boot.binfmt.emulatedSystems = mkDefault (lib.lists.optionals (hostPlatform.system != "aarch64-linux") ["aarch64-linux"]);

  nix.optimise.dates = mkDefault ["Sun 22:00"];

  users.users = {
    "${config.hostSpec.username}" = {
      isNormalUser = true;
    };
  };

  # Keep compiler toolchains off installer ISOs so they stay under GitHub's 2 GiB cap.
  environment.systemPackages = lib.optionals (!(options ? isoImage)) [
    pkgs.clang
  ];
}
