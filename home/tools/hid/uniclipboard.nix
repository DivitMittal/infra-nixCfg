## UniClipboard (Unic v2): shared clipboard for the desk (L1, T2, L2's Windows
## boot through hosts/win/L2/uniclipboard.nix) and M1's Android app. Pairing is
## a one-time, interactive step (`unic device add`) and lives in each device's
## profile; see hosts/README.md.
{
  config,
  lib,
  hostPlatform,
  pkgs,
  ...
}: let
  package = pkgs.custom.uniclipboard-cli-bin;
  unic = "${package}/bin/unic";
  unicd = "${package}/bin/unicd";
  # Same desk as Lan Mouse. Other hosts get the CLI without a daemon.
  deskHost = builtins.elem config.hostSpec.hostName ["L1" "T2"];
  environment.PATH = "${package}/bin:/usr/bin:/bin";
in {
  home.packages = [package];

  # Bound to Sway like Lan Mouse: without a Wayland session there is no
  # clipboard to sync, and the daemon would start blind to it.
  systemd.user.services.uniclipboard = lib.mkIf (hostPlatform.isLinux && deskHost) {
    Unit = {
      Description = "UniClipboard clipboard sync";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
    };
    Service = {
      ExecStart = unicd;
      Environment = lib.mapAttrsToList (name: value: "${name}=${value}") environment;
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = ["sway-session.target"];
  };

  launchd.agents.uniclipboard = lib.mkIf (hostPlatform.isDarwin && deskHost) {
    enable = true;
    config = {
      ProgramArguments = [unicd];
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      EnvironmentVariables = environment;
      StandardOutPath = "${config.xdg.cacheHome}/uniclipboard.log";
      StandardErrorPath = "${config.xdg.cacheHome}/uniclipboard.err.log";
    };
  };

  # Settings live in the profile's config.toml; `unic config set` validates
  # each value. Telemetry is on by default upstream, so switch it off. Skipped
  # until `unic init` has created the profile.
  home.activation.uniclipboardConfig = lib.mkIf deskHost (lib.hm.dag.entryAfter ["writeBoundary"] ''
    if [ -e "$(${unic} profile path 2>/dev/null)/config.toml" ]; then
      for key in telemetry.enabled telemetry.logs.enabled telemetry.metrics.enabled telemetry.analytics.enabled telemetry.traces.enabled; do
        $DRY_RUN_CMD ${unic} config set "$key" false >/dev/null
      done
    fi
  '');

  # `unic service enable` (and v1's `uniclip service start`) install their own
  # login entries pinned to one store path, which breaks once that path is
  # collected. Retire them before the Home Manager agent loads.
  home.activation.retireUniclipService =
    lib.mkIf (hostPlatform.isDarwin && deskHost)
    (lib.hm.dag.entryBefore ["setupLaunchAgents"] ''
      for plist in "$HOME"/Library/LaunchAgents/app.uniclipboard.cli.*.plist "$HOME"/Library/LaunchAgents/*unicd-login*.plist; do
        [ -e "$plist" ] || continue
        $DRY_RUN_CMD /bin/launchctl bootout "gui/$(id -u)" "$plist" 2>/dev/null || true
        $DRY_RUN_CMD rm -f "$plist"
      done
    '');
}
