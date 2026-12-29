# Declaratively grant Developer Tools (kTCCServiceDeveloperTool) in the system
# TCC.db to L1's terminal app bundles so syspolicyd/Gatekeeper skips repeated
# scanning of locally compiled binaries.
#
# Targets the SYSTEM TCC.db (writable as root here because yabai's scripting
# addition already requires SIP filesystem protection off), matching
# yabai.nix and lan-mouse.nix. Uses bundle IDs (client_type = 0) and skips
# rows that are already allowed (auth_value = 2) so existing csreq blobs are
# preserved; rows present with auth_value != 2 (e.g. com.apple.Terminal,
# currently 0) are updated with `-e` only instead of `-i` (INSERT OR REPLACE).
#
# CLI editors (neovim, doom emacs-nox, vim) inherit their terminal's
# responsible process. GUI editors (VS Code, PyCharm) are disabled in home/.
# Rex spawns shells through Rex Server.app (com.superlogical.rex.server), not
# Rex.app (com.superlogical.rex); both are included so either responsible
# process is covered.
#
# Notes for macOS 26.7.5 (Tahoe):
# - DevToolsSecurity is already enabled on L1; this only toggles TCC access.
# - tccutil -i inserts rows with csreq = NULL (matching Apple's own
#   com.apple.Terminal kTCCServiceDeveloperTool row on L1). Verify in System
#   Settings > Privacy & Security > Developer Tools after `hts`; tccd may
#   require restarting the terminal/Rex Server (or rebooting) to pick up
#   changes for already-running sessions.
# - ASL1 imports this directory too via import-tree; gated to L1 like
#   lan-mouse.nix and warp.nix.
{
  config,
  lib,
  pkgs,
  ...
}: let
  tcc = lib.getExe pkgs.customDarwin.tccutil;
  service = "kTCCServiceDeveloperTool";
  tccDb = "/Library/Application Support/com.apple.TCC/TCC.db";
  home = config.hostSpec.home;

  # Only signed bundles installed on L1. Home Manager Apps/Rex.app is the real
  # Developer ID bundle (unlike Home Manager Trampolines/Rex.app, which is
  # ad-hoc signed).
  targets = [
    {
      name = "Rex";
      bundleId = "com.superlogical.rex";
      app = "${home}/Applications/Home Manager Apps/Rex.app";
    }
    {
      name = "Rex Server";
      bundleId = "com.superlogical.rex.server";
      app = "${home}/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app";
    }
    {
      name = "WezTerm";
      bundleId = "com.github.wez.wezterm";
      app = "/Applications/WezTerm.app";
    }
    {
      name = "Terminal";
      bundleId = "com.apple.Terminal";
      app = "/System/Applications/Utilities/Terminal.app";
    }
  ];

  mkGrantScript = {
    name,
    bundleId,
    app,
  }: let
    escapedApp = lib.escapeShellArg app;
    escapedReq = lib.escapeShellArg ''identifier "${bundleId}"'';
    escapedId = lib.escapeShellArg bundleId;
  in ''
    if [[ -d ${escapedApp} ]]; then
      if devtools_tcc_state=$(/usr/bin/sqlite3 -readonly "file:$devtools_tcc_db?mode=ro" \
        "SELECT auth_value FROM access WHERE service = '${service}' AND client = '${bundleId}' AND client_type = 0 AND indirect_object_identifier = 'UNUSED' LIMIT 1;" 2>/dev/null); then
        if [[ "$devtools_tcc_state" == "2" ]]; then
          : # already granted; leave row (and any csreq) untouched
        elif ! /usr/bin/codesign --verify -R=${escapedReq} ${escapedApp} >/dev/null 2>&1; then
          echo "   warning: ${name} at ${app} failed codesign check for ${bundleId}; skipping." >&2
        elif [[ -n "$devtools_tcc_state" ]]; then
          if "${tcc}" -s ${service} -e ${escapedId} >/dev/null; then
            echo "   enabled ${service} for ${name} (${bundleId})"
          else
            echo "   warning: tccutil could not enable ${service} for ${name} (${bundleId}); check System Settings." >&2
          fi
        else
          if "${tcc}" -s ${service} -i ${escapedId} -e ${escapedId} >/dev/null; then
            echo "   granted ${service} to ${name} (${bundleId})"
          else
            echo "   warning: tccutil could not grant ${service} to ${name} (${bundleId}); check System Settings." >&2
          fi
        fi
      else
        echo "   warning: could not query $devtools_tcc_db for ${bundleId}; skipping." >&2
      fi
    fi
  '';
in {
  system.activationScripts.postActivation.text = lib.mkIf (config.hostSpec.hostName == "L1") ''
    echo ">> developer-tools: syncing ${service} TCC grants..."
    devtools_tcc_db=${lib.escapeShellArg tccDb}
    if [[ ! -f "$devtools_tcc_db" ]]; then
      echo "   warning: system TCC database not found at $devtools_tcc_db; skipping." >&2
    else
      ${lib.concatMapStringsSep "\n" mkGrantScript targets}
    fi
  '';
}
