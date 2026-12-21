{
  config,
  lib,
  pkgs,
  hostPlatform,
  inputs,
  ...
}: let
  deferCli = config.infra.lazyPackages.cli;
in {
  home.packages =
    lib.attrsets.attrValues (
      lib.optionalAttrs (lib.elem hostPlatform.system pkgs.custom.nchat.meta.platforms) {
        inherit (pkgs.custom) nchat; # Telegram CLI; no x86_64-darwin release
      }
      // {
        telegram-tui = inputs.tgt.packages.${hostPlatform.system}.default;
        # gomuks (Matrix TUI) was removed from nixpkgs; its successors are
        # gomuks-web/desktop, not terminal clients, so it is dropped.
      }
    )
    ++ lib.optional (!deferCli) pkgs.custom.simplex-chat-cli;

  programs.deferredApps.cliPackages = lib.optional deferCli pkgs.custom.simplex-chat-cli;

  programs.discordo = {
    enable = true;
    settings = {
      keybinds.guilds_tree = {
        up = "Up";
        down = "Down";
      };
      keybinds.messages_list = {
        select_up = "Up";
        select_down = "Down";
        scroll_up = "Ctrl+Up";
        scroll_down = "Ctrl+Down";
      };
    };
  };
}
