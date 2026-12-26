## Quit Finder automatically at login on L1 (relies on QuitMenuItem = true).
## One-shot LaunchAgent (RunAtLoad only, no KeepAlive) so Finder stays open
## whenever launched manually afterwards.
##
## ASL1 imports this directory too; gated to L1.
{
  config,
  lib,
  pkgs,
  ...
}: let
  quitFinder = pkgs.writeShellScript "quit-finder" ''
    set -eu
    # Let macOS finish starting Finder during login before quitting it.
    /bin/sleep 5
    /usr/bin/osascript -e 'tell application "Finder" to if running then quit' \
      || echo "quit-finder: could not quit Finder" >&2
  '';
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    launchd.user.agents.quit-finder.serviceConfig = {
      ProgramArguments = [(toString quitFinder)];
      LimitLoadToSessionType = "Aqua";
      RunAtLoad = true;
      StandardErrorPath = "/tmp/quit-finder.err.log";
    };
  };
}
