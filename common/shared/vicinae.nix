## Shared Vicinae option layer, consumed by both Home Manager
## (home/gui/vicinae/setup.nix) and nix-win (common/hosts/win/vicinae.nix).
## Platform-specific bits (script dirs, font override priority) are layered
## on by each platform module.
{
  config,
  lib,
  ...
}: let
  cfg = config.shared.vicinae;
in {
  options.shared.vicinae = {
    fontSize = lib.mkOption {
      type = lib.types.int;
      default = 15;
      description = "Base normal font size for Vicinae.";
    };

    settings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      description = "Shared Vicinae settings written to nix.json.";
    };
  };

  config.shared.vicinae.settings = {
    # Hyper+Space, the key Raycast used. `control` is ⌘ and `super` is ⌃ on
    # macOS (Win key elsewhere), so this is all four modifiers on every
    # platform, matching kanata's hyper.
    global_shortcuts.toggle = "control+super+alt+shift+space";

    # Raycast-like window behaviour: hide when focus leaves, and start from
    # root search on the next open.
    close_on_focus_loss = true;
    pop_to_root_on_close = true;
    launcher_window = {
      compact_mode.enabled = true;
      # Square window. Inner radii are zeroed only in the Nix-built package
      # (overlays/custom.nix); the Windows release keeps its own.
      rounding = 0;
      client_side_decorations.rounding = 0;
    };

    # Default is 13pt on macOS, 10.5pt elsewhere. Headings scale from this.
    font.normal = {
      family = "CaskaydiaCove Nerd Font";
      size = cfg.fontSize;
    };

    # ctrl+j/k etc. in lists, in line with the rest of the setup.
    keybinding = "vim";

    # Updates come through Nix/scoop, not vicinae's own updater.
    updates.show_notice = false;
    telemetry.system_info = false;

    favorites = ["clipboard:history"];
    fallbacks = ["files:search"];

    providers = {
      # Type "ch" in root search to jump to clipboard history.
      clipboard.entrypoints.history.alias = "ch";
      # Hyper+n: open Vicinae Notes (no separate `notes:toggle` entrypoint exists).
      notes.entrypoints.search.shortcut = "control+super+alt+shift+n";
    };
  };
}
