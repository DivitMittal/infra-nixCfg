##########################################################################
#                               NOTES                                    #
##########################################################################
####################### Modify the launchctl plist (improved performance)
# plist xml can be found at "yabai --install-service (i.e. ~/Library/LaunchAgents/com.koekeishiya.yabai.plist)"
# Setting dash as the shell for yabai commands.
#
#  <key>EnvironmentVariables</key>
#  <dict>
#    <key>PATH</key>
#    <string>#{HOMEBREW_PREFIX}/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
# +  <key>SHELL</key>
# +  <string>/usr/local/bin/dash</string>
#  </dict>
######################## Managed by nix-darwin ############################
####################### Add yabai to sudoers
# sudo visudo -f /private/etc/sudoers.d/yabai
# input the line below into the file you are editing.
#       <user> ALL=(root) NOPASSWD: sha256:<hash> <yabai> --load-sa  # replace <yabai> with the path to the yabai binary (output of: which yabai).
# replace <user> with your username (output of: whoami).
# replace <hash> with the sha256 hash of the yabai binary (output of: shasum -a 256 $(which yabai)).
# this hash must be updated manually after running brew upgrade.
#######################  Loading the scripting addition (SIP must be disabled)
# yabai -m signal --add event=dock_did_restart action="sudo yabai --load-sa"
# sudo yabai --load-sa
##############################################################################
{
  config,
  pkgs,
  lib,
  ...
}: let
  yabaiBin = "${config.services.yabai.package}/bin/yabai";
  tcc = lib.getExe pkgs.customDarwin.tccutil;
  tccPrune = lib.getExe pkgs.customDarwin.tcc-prune;
in {
  services.yabai = {
    enable = true;
    package = pkgs.yabai;

    enableScriptingAddition = true;

    config = {
      mouse_follows_focus = "off";
      focus_follows_mouse = "off";
      window_origin_display = "default";
      window_placement = "second_child";
      window_zoom_persist = "off";
      window_shadow = "off";
      window_animation_duration = 0.0;
      window_opacity = "off";
      window_opacity_duration = 0.0;
      active_window_opacity = 1.0;
      normal_window_opacity = 1.0;
      insert_feedback_color = "0xffd75f5f";
      split_ratio = 0.50;
      split_type = "auto";
      auto_balance = "off";
      top_padding = 8;
      bottom_padding = 8;
      left_padding = 8;
      right_padding = 8;
      window_gap = 8;
      layout = "float";
      mouse_modifier = "fn";
      mouse_action1 = "move";
      mouse_action2 = "resize";
      mouse_drop_action = "swap";
      external_bar = "off:0:0";
    };

    extraConfig = ''
      ## Reload scripting addition when Dock restarts (e.g. killall Dock / crash)
      # Use the exact store path so sudo matches nix-darwin's /etc/sudoers.d/yabai rule.
      yabai -m signal --add event=dock_did_restart action="/usr/bin/sudo -n ${yabaiBin} --load-sa"
      # Also load once at yabai startup in case yabai-sa ran before Dock was ready.
      /usr/bin/sudo -n ${yabaiBin} --load-sa || true

      ## Ignore
      yabai -m rule --add app="^System Settings$"             manage=off
      yabai -m rule --add app="^Vicinae$"                     manage=off
      yabai -m rule --add app="^JetBrains Toolbox$"           manage=off
      yabai -m rule --add app="^Karabiner-Elements$"          manage=off
      yabai -m rule --add app="^Karabiner-EventViewer$"       manage=off
      yabai -m rule --add app="^Karabiner-NotificatonWindow$" manage=off

      ## Transparent apps
      # Disabled along with VS Code / Obsidian:
      # yabai -m rule --add app="^Code$"        opacity=0.97
      # yabai -m rule --add app="^Obsidian$"    opacity=0.97
      yabai -m rule --add app="^REAPER$"      opacity=0.97
      yabai -m rule --add app="^Finder$"      opacity=0.97
      # Rex has no native opacity setting, match lib/palette.nix opacity.terminal
      yabai -m rule --add app="^Rex$"         opacity=0.85
    '';
  };

  # NOTE: Do not override launchd.daemons.yabai-sa.serviceConfig.KeepAlive here.
  # yabai --load-sa is a one-shot loader that exits 0 once injected; forcing
  # KeepAlive = true causes a launchd respawn storm. nix-darwin already sets
  # KeepAlive.SuccessfulExit = false (retry only on failure) and Dock restarts
  # are handled by the dock_did_restart signal above.

  # Pre-grant Accessibility to the current yabai store path so a rebuild
  # (which moves yabai to a new /nix/store/<hash>) does NOT re-trigger the
  # System Settings toggle, then drop grants held by older yabai store paths
  # and by store paths already garbage-collected, so rebuilds stop piling up
  # TCC rows. Targets the SYSTEM TCC.db (writable as root here because yabai's
  # scripting addition already requires SIP filesystem protection off).
  # Best-effort: failures are reported but never abort activation.
  # Uses the predefined `postActivation` slot because nix-darwin's renderer
  # silently drops custom-named activation scripts. Not mkForce: other modules
  # (e.g. the spicetify hosts block) append to the same slot.
  system.activationScripts.postActivation.text = ''
    echo ">> yabai: syncing Accessibility TCC grant for current binary path..."
    if ! "${tcc}" -i "${yabaiBin}" -s kTCCServiceAccessibility >/dev/null \
      || ! "${tcc}" -e "${yabaiBin}" -s kTCCServiceAccessibility >/dev/null; then
      echo "   warning: tccutil could not grant Accessibility to ${yabaiBin};" >&2
      echo "   enable it once in System Settings > Privacy & Security." >&2
    fi
    "${tccPrune}" --apply --db system --quiet --superseded-by "${yabaiBin}" \
      || echo "   warning: tcc-prune failed to drop older yabai grants" >&2
    TCC_PRUNE_USER=${lib.escapeShellArg config.system.primaryUser} \
      "${tccPrune}" --apply --quiet --nix-only --only path-gone \
      || echo "   warning: tcc-prune failed to drop garbage-collected store grants" >&2
  '';
}
