{
  pkgs,
  lib,
  hostPlatform,
  ai-nixCfg,
  ...
}: let
  customPkgs = ai-nixCfg.packages.${hostPlatform.system};
in {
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
    # leetcode-tui's flake uses darwin.apple_sdk_11_0 (removed even from the
    # 26.05 nixpkgs Intel Macs are pinned to) and its cargo build needs
    # oniguruma against current nixpkgs. The release binary, published for
    # x86_64-linux only, is packaged in ai-nixCfg as leetui.
    ++ lib.optional (customPkgs ? leetui) customPkgs.leetui
    ++ lib.optionals hostPlatform.isDarwin [
      pkgs.xcodes
      (lib.custom.mkZbxBin "unxip")
    ];
}
