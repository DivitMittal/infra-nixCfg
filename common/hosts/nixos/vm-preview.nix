# `nixos-rebuild build-vm --flake .#<host>`: boot a host's real configuration
# in a QEMU window before switching to it.
#
# Learned from nixarchy (modules/preview.nix). `virtualisation.vmVariant` is
# this configuration re-evaluated with qemu-vm.nix layered on, so everything
# below reaches ONLY the VM, never the host. mkDefault throughout so a host's
# own vmVariant wins.
#
#   nix run .#nixosConfigurations.T2.config.system.build.vm
#   ssh -p 2222 <user>@localhost   # if the host runs sshd
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkDefault mkForce;
  user = config.hostSpec.username;
in {
  virtualisation.vmVariant = {
    # Sway/wlroots under QEMU has no usable EGL; force software rendering.
    # LIBGL_ALWAYS_SOFTWARE would cripple a real GPU, which is why this is
    # VM-only by construction.
    environment.sessionVariables = {
      WLR_RENDERER_ALLOW_SOFTWARE = mkDefault "1";
      WLR_NO_HARDWARE_CURSORS = mkDefault "1";
      LIBGL_ALWAYS_SOFTWARE = mkDefault "1";
    };

    virtualisation = {
      # qemu-vm defaults (1 GiB, 1 core) cannot carry a desktop session.
      memorySize = mkDefault 8192;
      cores = mkDefault 4;
      diskSize = mkDefault 16384;
      graphics = mkDefault true;
      # A list, so it merges with any forwards a host adds.
      forwardPorts = [
        {
          from = "host";
          host.port = 2222;
          guest.port = 22;
        }
      ];
    };

    # Hardware-bound bits of real hosts make no sense in the guest: the VM
    # has its own disk layout and no secrets key, so log in with a throwaway
    # password instead of whatever agenix would provide.
    users.mutableUsers = mkForce false;
    users.users.${user} = {
      hashedPasswordFile = mkForce null;
      initialPassword = mkForce "vm";
    };
    services.getty.helpLine = mkForce "VM preview of ${config.networking.hostName}: login ${user} / vm";
  };
}
