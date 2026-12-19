# Vicinae settings shared by home-manager (home/gui/vicinae/setup.nix) and
# Windows hosts (common/hosts/win/vicinae.nix). Platform-specific bits
# (script dirs, font size override priority) are layered on by each caller.
{fontSize ? 15}: {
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
    size = fontSize;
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
}
