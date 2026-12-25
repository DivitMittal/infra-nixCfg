## Remount /System/Volumes/Data with noatime on L1 (macOS APFS).
##
## A one-shot root LaunchDaemon applies the option on every boot (RunAtLoad
## only, no KeepAlive so launchd never respawns it after exit 0). postActivation
## applies it immediately on `hts` without a reboot and re-applies it even when
## the plist is unchanged.
##
## nobrowse must be passed explicitly: `mount -u` builds its option set from
## /etc/fstab (which has no entry for /System/Volumes/Data) plus -o, so omitting
## nobrowse clears it and exposes the Data volume in Finder.
##
## ASL1 imports this directory too; gated to L1.
{
  config,
  lib,
  ...
}: let
  mount = "/sbin/mount";
  target = "/System/Volumes/Data";
  opts = "noatime,nobrowse";
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    launchd.daemons.noatime = {
      serviceConfig = {
        ProgramArguments = [mount "-u" "-w" "-o" opts target];
        RunAtLoad = true;
        StandardErrorPath = "/var/log/noatime.log";
      };
    };

    system.activationScripts.postActivation.text = lib.mkAfter ''
      if ! ${mount} | grep -qE ' on ${target} \((noatime|.*, noatime)(,|\))'; then
        echo ">> mount: enabling noatime on ${target}..."
        ${mount} -u -w -o ${opts} ${target} \
          || echo "   warning: could not remount ${target} with ${opts}" >&2
      fi
    '';
  };
}
