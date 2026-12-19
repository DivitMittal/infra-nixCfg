## Human-facing chat TUIs. Agent-facing CLIs (matrix-commander-rs, ii) live in
## ai-nixCfg's config/home/comms.nix.
{
  lib,
  pkgs,
  hostPlatform,
  inputs,
  ...
}: {
  home.packages = lib.attrsets.attrValues (
    {
      inherit
        (pkgs.custom)
        simplex-chat-cli # SimpleX messaging CLI
        # wacli (WhatsApp CLI) comes from ai-nixCfg's messaging module
        ;
    }
    // lib.optionalAttrs (lib.elem hostPlatform.system pkgs.custom.nchat.meta.platforms) {
      inherit (pkgs.custom) nchat; # Telegram CLI; no x86_64-darwin release
    }
    // {
      telegram-tui = inputs.tgt.packages.${hostPlatform.system}.default;
      ## npm-only (Node >= 22), not in nixpkgs. Doubles as an agent tool: its
      ## non-TUI subcommands accept `-o json`.
      instagram-cli = lib.custom.mkBunxBin "instagram-cli" "@i7m/instagram-cli@latest";
      # gomuks (Matrix TUI) was removed from nixpkgs; its successors are
      # gomuks-web/desktop, not terminal clients, so it is dropped.
    }
  );

  ## Matrix TUI. Login is interactive (password/SSO); the session is stored
  ## under ~/.local/share/iamb, so only the profile's user_id belongs in config.
  programs.iamb.enable = true;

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
