# Disposable NixOS sandboxes as microvm.nix guests, run on the host.
#
# Learned from nixarchy (modules/services/microvm.nix + microvm/templates):
# - guests share the host's /nix/store read-only over virtiofs, so a sandbox
#   costs almost no disk and boots in seconds;
# - user-mode (slirp) networking: no bridge, no host network changes;
# - one working directory shared read-write, never $HOME, so an agent or
#   untrusted build inside cannot read keys or dotfiles;
# - `ephemeral` sandboxes keep no root volume: every boot starts clean.
#
# Unlike distrobox (boxes.nix), this IS an isolation boundary: separate kernel.
#
# Opt in per host:
#   sandboxes = {
#     enable = true;
#     vms.scratch = {};                       # bare shell guest
#     vms.agent = { mem = 8192; vcpu = 4; share = "/srv/agent-work"; };
#   };
# Then: systemctl start microvm@scratch   /   ssh -p 2201 root@localhost
{
  inputs,
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkOption mkIf types;
  cfg = config.sandboxes;
  userCfg = config.users.users.${config.hostSpec.username};
  inherit (userCfg) home;
  authorizedKeys = userCfg.openssh.authorizedKeys.keys;

  vmModule = name: vm: {
    imports = [inputs.microvm.nixosModules.microvm];
    networking.hostName = name;
    system.stateVersion = config.system.stateVersion;

    microvm = {
      hypervisor = "qemu";
      inherit (vm) mem vcpu;
      shares =
        [
          {
            tag = "ro-store";
            source = "/nix/store";
            mountPoint = "/nix/.ro-store";
            proto = "virtiofs";
          }
        ]
        ++ lib.optional (vm.share != null) {
          tag = "work";
          source = vm.share;
          mountPoint = "/work";
          proto = "virtiofs";
        };
      volumes = lib.optional (!vm.ephemeral) {
        image = "root.img";
        mountPoint = "/var";
        size = 8192;
      };
      interfaces = [
        {
          type = "user";
          id = "vm-${name}";
          inherit (vm) mac;
        }
      ];
      forwardPorts = [
        {
          from = "host";
          host.port = vm.sshPort;
          guest.port = 22;
        }
      ];
    };

    services.openssh = {
      enable = true;
      settings.PasswordAuthentication = false;
    };
    users.users.root.openssh.authorizedKeys.keys = authorizedKeys;
    environment.systemPackages = with pkgs; [git curl vim];
  };
in {
  imports = [inputs.microvm.nixosModules.host];

  options.sandboxes = {
    enable = mkEnableOption "microvm.nix disposable sandboxes";

    vms = mkOption {
      default = {};
      type = types.attrsOf (types.submodule {
        options = {
          mem = mkOption {
            type = types.int;
            default = 2048;
            description = "Guest RAM in MiB.";
          };
          vcpu = mkOption {
            type = types.int;
            default = 2;
          };
          share = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = "Host directory mounted read-write at /work. Never point this at $HOME.";
          };
          ephemeral = mkOption {
            type = types.bool;
            default = true;
            description = "No persistent /var volume; every boot is clean.";
          };
          sshPort = mkOption {
            type = types.port;
            description = "Host port forwarded to the guest's sshd.";
          };
          mac = mkOption {
            type = types.str;
            default = "02:00:00:00:00:01";
          };
          autostart = mkOption {
            type = types.bool;
            default = false;
          };
          config = mkOption {
            type = types.deferredModule;
            default = {};
            description = "Extra NixOS config for the guest.";
          };
        };
      });
    };
  };

  config = {
    # The host module is always imported (options must exist), but only
    # does anything when sandboxes are enabled.
    microvm.host.enable = lib.mkDefault cfg.enable;

    microvm.vms = mkIf cfg.enable (lib.mapAttrs (name: vm: {
        inherit (vm) autostart;
        inherit pkgs;
        config = {
          imports = [(vmModule name vm) vm.config];
        };
      })
      cfg.vms);

    assertions =
      lib.mapAttrsToList (name: vm: {
        # Learned from nixarchy's refused-shares list: the point of a
        # sandbox is that it cannot see your keys and dotfiles.
        assertion = vm.share == null || lib.removeSuffix "/" vm.share != home;
        message = "sandboxes.vms.${name}.share must not be the home directory itself.";
      })
      cfg.vms;
  };
}
