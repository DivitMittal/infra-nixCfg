## Disable macOS low-priority I/O throttling on L1 (debug.lowpri_throttle_enabled = 0).
##
## A one-shot root LaunchDaemon re-applies the tunable on every boot (RunAtLoad
## only, no KeepAlive so launchd never respawns it after exit 0). postActivation
## applies it immediately on `hts` without a reboot and re-applies it even when
## the plist is unchanged.
##
## ASL1 imports this directory too; gated to L1.
{
  config,
  lib,
  ...
}: let
  sysctl = "/usr/sbin/sysctl";
  key = "debug.lowpri_throttle_enabled";
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    launchd.daemons.lowpri-throttle = {
      serviceConfig = {
        ProgramArguments = [sysctl "-w" "${key}=0"];
        RunAtLoad = true;
        StandardErrorPath = "/var/log/lowpri-throttle.log";
      };
    };

    system.activationScripts.postActivation.text = lib.mkAfter ''
      if [[ "$(${sysctl} -n ${key} 2>/dev/null)" != "0" ]]; then
        echo ">> sysctl: disabling low-priority I/O throttling..."
        ${sysctl} -w ${key}=0 \
          || echo "   warning: could not set ${key}=0" >&2
      fi
    '';
  };
}
