{
  config,
  pkgs,
  lib,
  hostPlatform,
  inputs,
  ...
}: let
  customPkgs = inputs.ai-nixCfg.packages.${hostPlatform.system};
  deferCli = config.infra.lazyPackages.cli;
  deferredClis =
    [pkgs.tokei]
    ## Meta's Muse Code agent CLI/TUI (proprietary release binary)
    ++ lib.optional (lib.elem hostPlatform.system pkgs.custom.muse-code-bin.meta.platforms) pkgs.custom.muse-code-bin;
in {
  home.packages =
    lib.attrsets.attrValues {
      inherit
        (pkgs)
        ## Programming Languages
        #tree-sitter
        ## java
        #jdk gradle
        ## lua
        lua
        ;
    }
    ++ lib.optionals (!deferCli) deferredClis
    # leetcode-tui's flake uses darwin.apple_sdk_11_0 (removed even from the
    # 26.05 nixpkgs Intel Macs are pinned to) and its cargo build needs
    # oniguruma against current nixpkgs. The release binary, published for
    # x86_64-linux only, is packaged in ai-nixCfg as leetui.
    ++ lib.optional (hostPlatform.system == "x86_64-linux") customPkgs.leetui
    ## muse.ai personal agent client (nikships/muse-cli)
    ++ [pkgs.custom.muse-cli]
    ## Grok Bot agents/groups/messages CLI (gbot)
    ++ [pkgs.custom.grok-bot-cli]
    ++ lib.optionals hostPlatform.isDarwin [
      pkgs.xcodes
      (lib.custom.mkZbxBin "unxip")
    ];

  programs.deferredApps.cliPackages = lib.optionals deferCli deferredClis;
}
