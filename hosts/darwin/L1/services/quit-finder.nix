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
    set -u
    # Login starts Finder at about the same time as this agent.
    for _ in {1..30}; do
      pid=$(/usr/bin/pgrep -x -u "$UID" Finder) && break
      /bin/sleep 1
    done
    [[ -n "$pid" ]] || exit 0

    # `hts` also runs this whenever the agent changes. A Finder older than two
    # minutes wasn't started by this login, so leave it and its windows alone.
    [[ "$(/bin/ps -o etime= -p "$pid")" =~ ^\ *0[01]:[0-9]{2}$ ]] || exit 0

    /bin/sleep 5
    # Never quit a replacement Finder opened during the delay.
    # NSRunningApplication needs no Automation permission. `tell application
    # "Finder"` does, and macOS would ask again whenever bash's store path changes.
    /usr/bin/osascript -l JavaScript - "$pid" >/dev/null <<'JXA' || echo "quit-finder: could not quit Finder" >&2
    ObjC.import("AppKit");
    function run(argv) {
      const apps = $.NSRunningApplication.runningApplicationsWithBundleIdentifier("com.apple.finder");
      for (let i = 0; i < apps.count; i++) {
        const app = apps.objectAtIndex(i);
        if (app.processIdentifier === Number(argv[0]) && !app.terminate) throw new Error("quit refused");
      }
    }
    JXA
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
