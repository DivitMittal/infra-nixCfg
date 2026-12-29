## Performance sysctl tunables for L1.
##
## A single one-shot root LaunchDaemon re-applies all keys on every boot
## (RunAtLoad only, no KeepAlive so launchd never respawns after exit 0).
## postActivation applies any drifted key immediately on `hts` without reboot.
##
## ASL1 imports this directory too; gated to L1.
{
  config,
  lib,
  pkgs,
  ...
}: let
  sysctl = "/usr/sbin/sysctl";
  settings = {
    # Stop macOS from throttling background/low-priority disk I/O (nix, git, rg, compilers).
    "debug.lowpri_throttle_enabled" = "0";
    # Double vnode cache (default 263168) to keep more Nix store & repo metadata hot.
    "kern.maxvnodes" = "524288";
    # Raise TCP buffers (default 131072) and disable delayed ACK for snappy LAN transfers.
    "net.inet.tcp.sendspace" = "524288";
    "net.inet.tcp.recvspace" = "524288";
    "net.inet.tcp.delayed_ack" = "0";
  };
  kvArgs = lib.mapAttrsToList (k: v: "${k}=${v}") settings;

  applyScript = pkgs.writeShellScript "sysctl-tune" ''
    ${lib.concatMapStrings (k: let
      v = settings.${k};
    in ''
      if [[ "$(${sysctl} -n ${k} 2>/dev/null)" != ${lib.escapeShellArg v} ]]; then
        ${sysctl} -w ${lib.escapeShellArg "${k}=${v}"} \
          || echo "   warning: could not set ${k}=${v}" >&2
      fi
    '') (builtins.attrNames settings)}
  '';
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    launchd.daemons.sysctl-tune = {
      serviceConfig = {
        ProgramArguments = [sysctl "-w"] ++ kvArgs;
        RunAtLoad = true;
        StandardErrorPath = "/var/log/sysctl-tune.log";
      };
    };

    system.activationScripts.postActivation.text = lib.mkAfter ''
      echo ">> sysctl: enforcing L1 performance tunables..."
      ${applyScript}
    '';
  };
}
