# Shared macOS hotkeys, Spaces, and menubar polish (auto-imported for all
# Darwin hosts via `import-tree` in flake/builders/mkCfg.nix).
# Ported selectively from https://github.com/RGBCube/ncc (branch `dentride`,
# modules/darwin-wm.mod.nix & modules/darwin-desktop.mod.nix).
#
# Intentionally NOT remapped here: Spotlight (64), Spaces switching (79-82),
# screenshots (28-31, 184), input sources (60-61), Mission Control overview (32),
# and Fn/Globe dictation (179).
#
# NOTE: nix-darwin applies `CustomUserPreferences` via `defaults write <domain>
# <key> '<plist>'`, which replaces the entire `AppleSymbolicHotKeys` dictionary
# on disk. Omitted keys fall back to macOS system defaults until explicitly
# declared in a host config or modified in System Settings.
{
  config,
  lib,
  pkgs,
  ...
}: let
  disableHotkey = {enabled = false;};

  # Compiled CoreGraphics helper to apply symbolic hotkey changes to the live
  # WindowServer table without requiring a logout/reboot.
  reloadSymbolicHotkey = pkgs.stdenv.mkDerivation {
    pname = "reload-symbolic-hotkey";
    version = "1.0.0";

    src = pkgs.writeText "reload-symbolic-hotkey.c" ''
      #include <errno.h>
      #include <stdbool.h>
      #include <stdint.h>
      #include <stdio.h>
      #include <stdlib.h>

      typedef int32_t CGError;
      typedef int32_t CGSSymbolicHotKey;
      typedef uint16_t CGKeyCode;
      typedef uint32_t CGSModifierFlags;
      typedef uint16_t unichar;

      extern CGError CGSSetSymbolicHotKeyEnabled(CGSSymbolicHotKey hotKey, bool enabled);
      extern CGError CGSSetSymbolicHotKeyValue(
          CGSSymbolicHotKey hotKey,
          unichar keyEquivalent,
          CGKeyCode virtualKeyCode,
          CGSModifierFlags modifiers);

      static uint32_t parseUint32(const char *value) {
        if (value[0] < '0' || value[0] > '9') {
          fprintf(stderr, "invalid integer: %s\n", value);
          exit(2);
        }

        errno = 0;
        char *end = NULL;
        unsigned long parsed = strtoul(value, &end, 10);

        if (errno != 0 || end == value || *end != '\0' || parsed > UINT32_MAX) {
          fprintf(stderr, "invalid integer: %s\n", value);
          exit(2);
        }

        return (uint32_t)parsed;
      }

      int main(int argc, char **argv) {
        if (argc != 3 && argc != 6) {
          fprintf(stderr, "usage: %s <id> <enabled> [char keycode modifiers]\n", argv[0]);
          return 2;
        }

        CGSSymbolicHotKey id = (CGSSymbolicHotKey)parseUint32(argv[1]);
        bool enabled = parseUint32(argv[2]) != 0;

        CGError value_error = 0;
        if (argc == 6) {
          unichar key_equivalent = (unichar)parseUint32(argv[3]);
          CGKeyCode virtual_key_code = (CGKeyCode)parseUint32(argv[4]);
          CGSModifierFlags modifiers = (CGSModifierFlags)parseUint32(argv[5]);
          value_error = CGSSetSymbolicHotKeyValue(id, key_equivalent, virtual_key_code, modifiers);
        }

        CGError enabled_error = CGSSetSymbolicHotKeyEnabled(id, enabled);

        return value_error == 0 && enabled_error == 0 ? 0 : 1;
      }
    '';

    dontUnpack = true;
    dontConfigure = true;

    buildPhase = ''
      $CC -O2 -Wall -Wextra -Werror \
        -framework CoreGraphics \
        -o reload-symbolic-hotkey "$src"
    '';

    installPhase = ''
      mkdir -p "$out/bin"
      install -m755 reload-symbolic-hotkey "$out/bin/"
    '';

    meta = {
      mainProgram = "reload-symbolic-hotkey";
      platforms = lib.platforms.darwin;
    };
  };

  symbolicHotKeys =
    config.system.defaults.CustomUserPreferences."com.apple.symbolichotkeys".AppleSymbolicHotKeys or {};

  # Serialize configured entries as arrays of [id, enabled] or
  # [id, enabled, char, keycode, modifiers] (only for 3-parameter standard binds).
  hotkeysJson = pkgs.writeText "symbolic-hotkeys.json" (builtins.toJSON (
    lib.mapAttrsToList (
      id: entry: let
        enabledRaw = entry.enabled or false;
        enabledInt =
          if lib.isBool enabledRaw
          then
            if enabledRaw
            then "1"
            else "0"
          else toString enabledRaw;
        params = entry.value.parameters or null;
        isStandard =
          (entry.value.type or "standard")
          == "standard"
          && lib.isList params
          && builtins.length params == 3;
      in
        [
          id
          enabledInt
        ]
        ++ lib.optionals isStandard (map toString params)
    )
    symbolicHotKeys
  ));

  # Wrapped in its own script so `exit 0` and local helpers/vars cannot affect
  # other modules concatenated into `system.activationScripts.postActivation.text`.
  postActivationScript = pkgs.writeShellScript "darwin-hotkeys-post-activation" ''
    user=${lib.escapeShellArg config.system.primaryUser}
    uid="$(/usr/bin/id -u -- "$user" 2>/dev/null || true)"
    if [ -z "$uid" ]; then
      echo "   warning: hotkeys: could not resolve uid for $user; skipping live reload" >&2
      exit 0
    fi

    run_as_user() {
      /bin/launchctl asuser "$uid" /usr/bin/sudo --set-home --user "$user" -- "$@"
    }

    # Hide Spotlight icon from the menu bar (lives in -currentHost domain).
    run_as_user /usr/bin/defaults -currentHost write com.apple.Spotlight MenuItemHidden -int 1 \
      || echo "   warning: hotkeys: failed to hide Spotlight menu bar icon" >&2

    # Restart TextInputMenuAgent so `com.apple.TextInputMenu.visible = false` applies.
    run_as_user /usr/bin/killall TextInputMenuAgent >/dev/null 2>&1 || true

    echo ">> hotkeys: reloading symbolic hotkeys..."
    failed=0
    while IFS=$'\t' read -r -a args; do
      [ "''${#args[@]}" -ge 2 ] || continue
      if ! run_as_user ${lib.getExe reloadSymbolicHotkey} "''${args[@]}"; then
        failed=$((failed + 1))
      fi
    done < <(${lib.getExe pkgs.jq} -r '.[] | map(tostring) | @tsv' ${hotkeysJson})

    if [ "$failed" -gt 0 ]; then
      echo "   warning: hotkeys: failed to reload $failed entry/entries (normal without an active GUI session)" >&2
    fi
  '';
in {
  system.defaults = {
    NSGlobalDomain = {
      # Keep yabai/Space focus explicit instead of auto-switching on app activation.
      AppleSpacesSwitchOnActivate = lib.mkDefault false;
    };

    CustomUserPreferences = {
      "com.apple.dock".workspaces-auto-swoosh = lib.mkDefault false;

      # Complement `CustomSystemPreferences."com.apple.AdLib"` in defaultsPrefs.nix
      # without duplicating keys already managed there.
      "com.apple.AdLib" = {
        forceLimitAdTracking = lib.mkDefault true;
        personalizedAdsMigrated = lib.mkDefault false;
      };

      "com.apple.TextInputMenu".visible = lib.mkDefault false;

      # Disable universally noisy default macOS shortcuts that conflict with
      # custom WMs and hotkeys while leaving Spotlight, Spaces, screenshots,
      # input sources, and Mission Control overview untouched.
      "com.apple.symbolichotkeys".AppleSymbolicHotKeys = {
        ## Keyboard focus / navigation
        "7" = disableHotkey; # Move focus to the menu bar
        "8" = disableHotkey; # Move focus to the Dock
        "9" = disableHotkey; # Move focus to active or next window
        "10" = disableHotkey; # Move focus to the window toolbar
        "11" = disableHotkey; # Move focus to the floating window
        "12" = disableHotkey; # Change the way Tab moves focus
        "13" = disableHotkey; # Full Keyboard Access toggle / next window
        "27" = disableHotkey; # Move focus to next window in app

        ## Accessibility zoom / display / contrast
        "15" = disableHotkey; # Turn zoom on or off
        "17" = disableHotkey; # Zoom in
        "19" = disableHotkey; # Zoom out
        "21" = disableHotkey; # Invert colors
        "23" = disableHotkey; # Turn zoom image smoothing on or off
        "25" = disableHotkey; # Increase contrast
        "26" = disableHotkey; # Decrease contrast

        ## Exposé / Mission Control redundant & slow variants (32 kept)
        "33" = disableHotkey; # Application Windows
        "34" = disableHotkey; # Mission Control (slow)
        "35" = disableHotkey; # Application Windows (slow)
        "36" = disableHotkey; # Show Desktop
        "37" = disableHotkey; # Show Desktop (slow)

        ## Dock / brightness / VoiceOver / system noise
        "52" = disableHotkey; # Turn Dock hiding on/off
        "53" = disableHotkey; # Decrease display brightness (F14)
        "54" = disableHotkey; # Increase display brightness (F15)
        "57" = disableHotkey; # Move focus to status menus
        "59" = disableHotkey; # Turn VoiceOver on or off
        "65" = disableHotkey; # Finder search window (opens Spotlight on Tahoe)
        "98" = disableHotkey; # Show Help menu
        "156" = disableHotkey; # Trackpad handwriting
        "159" = disableHotkey; # Show contextual menu
        "162" = disableHotkey; # Accessibility controls
        "164" = disableHotkey; # Hidden Control-alone modifier hotkey
        "181" = disableHotkey; # Save Touch Bar screenshot
        "182" = disableHotkey; # Copy Touch Bar screenshot
        "190" = disableHotkey; # Quick Note

        ## Sequoia / Tahoe window tiling (managed by yabai/Raycast)
        "233" = disableHotkey; # Minimize window
        "237" = disableHotkey; # Fill window
        "238" = disableHotkey; # Center window
        "239" = disableHotkey; # Restore window to previous size
        "240" = disableHotkey; # Tile window to left half
        "241" = disableHotkey; # Tile window to right half
        "242" = disableHotkey; # Tile window to top half
        "243" = disableHotkey; # Tile window to bottom half
        "248" = disableHotkey; # Arrange windows left and right
        "249" = disableHotkey; # Arrange windows right and left
        "250" = disableHotkey; # Arrange windows top and bottom
        "251" = disableHotkey; # Arrange windows bottom and top
      };
    };
  };

  system.activationScripts.postActivation.text = lib.mkAfter ''
    ${postActivationScript}
  '';
}
