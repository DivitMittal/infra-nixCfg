{
  lib,
  pkgs,
  config,
  ...
}: let
  inherit (lib) mkDefault;
  # The flake's own nixConfig caches (yazi, wezterm, numtide, vicinae), so a
  # build that doesn't accept flake config, or runs as an untrusted user,
  # still uses them. flake.nix stays the one place to list them.
  flakeCaches = (import ../../flake.nix).nixConfig;
in {
  nix = {
    enable = true;
    package = mkDefault pkgs.nixVersions.latest;
    checkConfig = mkDefault true;

    settings = {
      experimental-features = ["nix-command" "flakes"];
      accept-flake-config = mkDefault true;

      # Enable building aarch64 packages for nix-on-droid deployment
      # Uses Rosetta 2 (Apple Silicon), QEMU (Intel Mac/Linux)
      extra-platforms = mkDefault ["aarch64-linux" "aarch64-darwin"];

      # Fast failover for unreachable caches (e.g. T3's LAN attic when off-LAN or off).
      connect-timeout = mkDefault 2;
      stalled-download-timeout = mkDefault 15;
      http-connections = mkDefault 50;
      max-substitution-jobs = mkDefault 16;
      # Treat an unreachable substituter as a cache miss: try the next one or
      # build locally. Without it a down cache (T3's attic, off the LAN or
      # tailnet) fails the whole build after Nix's retries.
      fallback = true;
      log-lines = 25;
      min-free = mkDefault (5 * 1024 * 1024 * 1024); # 5 GiB
      max-free = mkDefault (20 * 1024 * 1024 * 1024); # 20 GiB
      warn-dirty = mkDefault true;

      use-xdg-base-directories = mkDefault true;
      substituters = lib.unique (
        [
          "https://divitmittal.cachix.org"
          "https://nix-community.cachix.org"
          "https://nix-on-droid.cachix.org"
        ]
        ++ flakeCaches.extra-substituters
        ++ [
          "https://pre-commit-hooks.cachix.org"
        ]
      );
      trusted-public-keys = lib.unique (
        [
          "divitmittal.cachix.org-1:Fx7nQrvET1RKTTrxQHMDP/Relbu072af/MFG4BYvpjw="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "nix-on-droid.cachix.org-1:56snoMJTXmE7wm+67YySRoTY64Zkivk9RT4QaKYgpkE="
        ]
        ++ flakeCaches.extra-trusted-public-keys
        ++ [
          "pre-commit-hooks.cachix.org-1:Pkk3Panw5AW24TOv6kz3PvLhlH8puAsJTBbOPmBo7Rc="
        ]
      );

      trusted-users = ["${config.hostSpec.username}"];
    };
  };
}
