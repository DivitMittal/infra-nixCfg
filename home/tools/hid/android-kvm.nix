{
  inputs,
  hostPlatform,
  lib,
  pkgs,
  ...
}: {
  imports = [inputs.android-kvm.homeManagerModules.android-kvm];

  programs.android-kvm = {
    enable = true;
    package = let
      upstream =
        (
          if hostPlatform.system == "x86_64-darwin"
          then lib.custom.withFlakeInputs inputs.android-kvm {nixpkgs = inputs.nixpkgs-2605;}
          else inputs.android-kvm
        ).packages.${
          hostPlatform.system
        }.default;
      # Same lan-mouse revision as inputs.lan-mouse, whose locked narHash is
      # the hash its source really has; the pinned android-kvm carries a stale one.
      lanMouseHash = "sha256-ASoPfU7pho5bpO7LkjufnDqVVlgGpt3gqdza5rtp/Hk=";
    in
      if hostPlatform.isLinux
      then
        upstream.overrideAttrs (_: {
          cargoDeps = pkgs.rustPlatform.importCargoLock {
            lockFile = "${inputs.android-kvm}/Cargo.lock";
            outputHashes = {
              "input-capture-0.4.0" = lanMouseHash;
              "input-event-0.4.0" = lanMouseHash;
            };
          };
        })
      else upstream;
    settings = {
      android-edge = "right";
      activation-pixels = 24;
      release-pixels = 4;
      poll-interval-ms = 16;
      pointer-scale = 1.0;
      audio-always-on = true;
      adb-binary = "adb";
      control-port = 0;

      scrcpy = {
        binary = "${pkgs.scrcpy}/bin/scrcpy";
        audio-enabled = true;
        audio-buffer-ms = 200;
        extra-args = [];
      };
    };
  };
}
