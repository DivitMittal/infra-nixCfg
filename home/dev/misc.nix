{
  pkgs,
  lib,
  hostPlatform,
  inputs,
  ...
}: {
  home.packages =
    lib.attrsets.attrValues {
      inherit
        (pkgs)
        ## General
        tokei
        ## Programming Languages
        #tree-sitter
        ## java
        #jdk gradle
        ## lua
        lua
        ;
    }
    # leetcode-tui's flake uses darwin.apple_sdk_11_0, removed even from the
    # 26.05 nixpkgs that Intel Macs are pinned to. Upstream now builds with
    # rustPlatform.buildRustPackage, so the old crate2nix onig_sys override
    # (which needed a `pkgs` argument) is gone.
    ++ lib.optional (hostPlatform.system != "x86_64-darwin")
    inputs.leetcode-tui.packages.${hostPlatform.system}.default
    ++ lib.optionals hostPlatform.isDarwin [
      pkgs.xcodes
      (lib.custom.mkZbxBin "unxip")
    ];
}
