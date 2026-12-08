{
  pkgs,
  lib,
  hostPlatform,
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
    # 26.05 nixpkgs that Intel Macs are pinned to, and its cargo build needs
    # oniguruma against current nixpkgs. Off until upstream builds again.
    ++ lib.optionals hostPlatform.isDarwin [
      pkgs.xcodes
      (lib.custom.mkZbxBin "unxip")
    ];
}
