# Distrobox "boxes": an Arch/Debian/Fedora userland on demand, for the rare
# tool that nixpkgs, nix-ld + envfs and a devshell all fail to provide.
#
# Learned from nixarchy (modules/services/boxes.nix):
# - rootless podman as the backend, docker-compatible socket left off;
# - declarative boxes as a `distrobox-assemble` INI, so they come back
#   identically after a rebuild instead of living only in shell history;
# - this is a compatibility layer, NOT a sandbox: a box shares $HOME, /dev and
#   the host root at /run/host. Use the microvm sandbox for isolation.
#
# Opt in per host:  boxes.enable = true;
#   distrobox enter arch      # boxes are assembled by a user unit at login
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkOption mkIf mkDefault types;
  cfg = config.boxes;
  user = config.hostSpec.username;
  ini = lib.generators.toINI {listsAsDuplicateKeys = true;} cfg.containers;
in {
  options.boxes = {
    enable = mkEnableOption "distrobox on rootless podman";

    containers = mkOption {
      type = types.attrsOf (types.attrsOf (types.oneOf [types.str types.bool types.int (types.listOf types.str)]));
      default = {
        arch = {
          image = "docker.io/library/archlinux:latest";
          additional_packages = "git base-devel";
          init = false;
          nvidia = false;
        };
        debian = {
          image = "docker.io/library/debian:stable";
          additional_packages = "git build-essential";
        };
      };
      description = ''
        Declared boxes, one `distrobox-assemble` section each, created for
        the primary user at login.
      '';
    };
  };

  config = mkIf cfg.enable {
    virtualisation.podman = {
      enable = mkDefault true;
      dockerCompat = mkDefault false;
      defaultNetwork.settings.dns_enabled = mkDefault true;
    };
    # Rootless podman needs subuid/subgid ranges for the user.
    users.users.${user}.autoSubUidGidRange = mkDefault true;

    environment.systemPackages = [pkgs.distrobox];

    # home-manager runs standalone in this repo, so the manifest lives in
    # /etc and a user unit (for the primary user only) assembles it. Same
    # INI that HM's programs.distrobox would write.
    environment.etc."distrobox/assemble.ini".text = ini;

    systemd.user.services.distrobox-assemble = {
      description = "Create declared distrobox boxes";
      wantedBy = ["default.target"];
      after = ["network-online.target"];
      unitConfig.ConditionUser = user;
      path = [pkgs.distrobox pkgs.podman "/run/wrappers"];
      restartTriggers = [ini];
      serviceConfig = {
        Type = "oneshot";
        TimeoutStartSec = "30min";
        ExecStart = "${lib.getExe' pkgs.distrobox "distrobox-assemble"} create --file /etc/distrobox/assemble.ini";
      };
    };
  };
}
