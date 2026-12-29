# Central deploy-rs registry for infra-nixCfg.
#
# Lives under ./hosts (not ./flake) because flake-parts modules imported via
# ./hosts reliably expose `flake.deploy.nodes` to the top-level `deploy`
# output, while `./flake` modules do not (empirically verified — the previous
# `flake/deploy.nix` registry was silently shadowed). flake-parts resolves
# `flake.deploy.nodes` with last-wins precedence across modules, so this file
# is the LAST entry in `hosts/default.nix`'s imports list to be the
# authoritative single source of truth for all deploy-rs nodes.
{
  inputs,
  lib,
  self,
  ...
}: let
  username = inputs.secrets.user.username;
  # Public VPS addresses/ports live in the private secrets.
  inherit (inputs.secrets.network) vps;
  vpsPortOpts = host:
    lib.optionals (host.sshPort != 22) ["-p" (toString host.sshPort)];

  activateNixOnDroid = configuration:
    inputs.deploy-rs.lib.aarch64-linux.activate.custom
    configuration.activationPackage
    "${configuration.activationPackage}/activate";

  ## Windows hosts (winConfigurations.*) are not deploy-rs nodes: the SSH
  ## target is Windows, which has no Nix to receive a closure. They deploy
  ## with `win-deploy <host>` (utils/win_deploy.sh) from the devshell.
  activateHome = system: configuration:
    inputs.deploy-rs.lib.${system}.activate.home-manager configuration;

  # deploy-rs's activate.nixos, except that its systemd-boot cleanup uses GNU
  # sed by absolute path. Upstream runs `sed` from the target's PATH, where
  # uutils-sed 0.1.1 (common/hosts/all/misc.nix) rejects the address
  # `/^default /` (trailing space). That step runs after the switch, so the
  # failure triggers a rollback that cannot re-activate and leaves the host on
  # the new system with its profile pointing at the old one.
  activateNixos = system: configuration: let
    inherit (configuration.config.boot.loader) systemd-boot efi;
  in
    (inputs.deploy-rs.lib.${system}.activate.custom
      // {
        dryActivate = "$PROFILE/bin/switch-to-configuration dry-activate";
        boot = "$PROFILE/bin/switch-to-configuration boot";
      })
    configuration.config.system.build.toplevel
    ''
      # work around https://github.com/NixOS/nixpkgs/issues/73404
      cd /tmp

      $PROFILE/bin/switch-to-configuration switch

      # https://github.com/serokell/deploy-rs/issues/31
      ${lib.optionalString systemd-boot.enable
        "${configuration.pkgs.gnused}/bin/sed -i '/^default /d' ${efi.efiSysMountPoint}/loader/loader.conf"}
    '';

  # All home-lab boxes are x86_64-linux and built on the target, since the
  # workstation may be macOS.
  mkHomelabNode = hostname: configuration: {
    inherit hostname;
    profiles.system = {
      sshUser = "root";
      user = "root";
      remoteBuild = true;
      path = activateNixos "x86_64-linux" configuration;
      sshOpts = ["-i" "/Users/div/.ssh/agenix/id_ed25519" "-o" "StrictHostKeyChecking=accept-new"];
    };
  };

  # Non-NixOS Linux hosts (systemConfigs.*). The node name doubles as the SSH
  # host name: point it at the machine in ~/.ssh/config, or pass `--hostname`.
  # Built on the target, because upstream has no x86_64-darwin CLI. The activation
  # exits 0 even when a unit fails to start, so check the units it manages and let
  # deploy-rs roll back.
  mkSystemManagerNode = hostname: configuration: {
    inherit hostname;
    profiles.system = {
      sshUser = "root";
      user = "root";
      remoteBuild = true;
      path =
        inputs.deploy-rs.lib.${configuration.hostSystem}.activate.custom
        configuration ''
          ${configuration}/bin/activate
          units=(${lib.escapeShellArgs (lib.attrNames configuration.config.build.services)})
          if systemctl is-failed --quiet "''${units[@]}"; then
            systemctl list-units --failed --no-legend "''${units[@]}"
            exit 1
          fi
        '';
      sshOpts = ["-i" "/Users/div/.ssh/agenix/id_ed25519" "-o" "StrictHostKeyChecking=accept-new"];
    };
  };

  mkDroidNode = {
    hostname,
    configuration,
    sshOpts,
  }: {
    inherit hostname;
    profiles.system = {
      sshUser = "nix-on-droid";
      user = "nix-on-droid";
      magicRollback = true;
      inherit sshOpts;
      path = activateNixOnDroid configuration;
    };
  };

  # Reached through `adb forward` (the devshell's <host>-adb-forward). Every
  # forwarded device is 127.0.0.1, so known_hosts needs a per-node alias.
  mkAdbDroidNode = {
    name,
    configuration,
    port,
    key,
  }:
    mkDroidNode {
      hostname = "127.0.0.1";
      inherit configuration;
      sshOpts = ["-p" (toString port) "-i" key "-o" "HostKeyAlias=${name}" "-o" "CheckHostIP=no"];
    };

  mkVpsHomeProfile = {
    system,
    configuration,
    sshOpts ? [],
  }: {
    profiles.home = {
      sshUser = username;
      user = username;
      inherit sshOpts;
      magicRollback = false;
      remoteBuild = true;
      path = activateHome system configuration;
    };
  };
in {
  flake.deploy.nodes = {
    # The phone, on Termux Launcher's Nix edition. Its fixed LAN address is a
    # router reservation (hosts/openwrt/R1); uid/gid are pinned in
    # hosts/droid/M1/M1.nix because the build happens off-device.
    M1 = mkDroidNode {
      hostname = "192.168.2.7";
      configuration = self.nixOnDroidConfigurations.M1;
      sshOpts = ["-p" "8022" "-i" "~/.ssh/agenix/id_ed25519" "-o" "HostKeyAlias=M1"];
    };

    M1-adb = mkAdbDroidNode {
      name = "M1-adb";
      configuration = self.nixOnDroidConfigurations.M1;
      port = 18022;
      key = "~/.ssh/agenix/id_ed25519";
    };

    # Home lab, reached over the LAN. T1's host address is static
    # (router-vm.nix); the rest resolve through the router's dnsmasq. Unlike
    # the VPSes, magicRollback stays on: a change that cuts SSH reverts by
    # itself instead of needing a trip to the box with a keyboard.
    T1 = mkHomelabNode "192.168.2.3" self.nixosConfigurations.T1;
    T2 = mkHomelabNode "T2.lan" self.nixosConfigurations.T2;
    T3 = mkHomelabNode "T3.lan" self.nixosConfigurations.T3;
    MON1 = mkHomelabNode "MON1.lan" self.nixosConfigurations.MON1;

    # Non-NixOS Linux.
    Linux1 = mkSystemManagerNode "Linux1" self.systemConfigs.Linux1;
    VPS3 = mkSystemManagerNode "VPS3" self.systemConfigs.VPS3;

    # Oracle Cloud A1 Flex VPS in Mumbai.
    VPS0 = {
      hostname = vps.VPS0.address;
      profiles.system = {
        sshUser = "root";
        user = "root";
        magicRollback = false;
        remoteBuild = true;
        path =
          inputs.deploy-rs.lib.aarch64-linux.activate.nixos
          self.nixosConfigurations.VPS0;
        sshOpts = vpsPortOpts vps.VPS0 ++ ["-i" "/Users/div/.ssh/agenix/id_ed25519" "-o" "StrictHostKeyChecking=accept-new"];
      };
    };

    "VPS0-home" =
      {
        hostname = vps.VPS0.address;
      }
      // mkVpsHomeProfile {
        system = "aarch64-linux";
        configuration = self.homeConfigurations.VPS0;
        sshOpts = vpsPortOpts vps.VPS0 ++ ["-i" "/Users/div/.ssh/agenix/id_ed25519" "-o" "StrictHostKeyChecking=accept-new"];
      };

    # Mumbai KVM VPS — deployed over the public NAT port
    # (vps.VPS1.sshPort → internal :22). deploy-rs connects as root (key-only,
    # PermitRootLogin prohibit-password) and activates directly;
    # magicRollback disabled to avoid false rollbacks over the NAT path.
    VPS1 = {
      hostname = vps.VPS1.address;
      profiles.system = {
        sshUser = "root";
        user = "root";
        sshOpts = vpsPortOpts vps.VPS1;
        magicRollback = false;
        remoteBuild = true;
        path =
          inputs.deploy-rs.lib.x86_64-linux.activate.nixos
          self.nixosConfigurations.VPS1;
      };
    };

    "VPS1-home" =
      {
        hostname = vps.VPS1.address;
      }
      // mkVpsHomeProfile {
        system = "x86_64-linux";
        configuration = self.homeConfigurations.VPS1;
        sshOpts = vpsPortOpts vps.VPS1;
      };

    # Germany IPv6-only KVM VPS for server/background workloads.
    VPS2 = {
      hostname = vps.VPS2.address;
      profiles.system = {
        sshUser = "root";
        user = "root";
        magicRollback = false;
        remoteBuild = true;
        path =
          inputs.deploy-rs.lib.x86_64-linux.activate.nixos
          self.nixosConfigurations.VPS2;
        sshOpts = vpsPortOpts vps.VPS2 ++ ["-i" "/Users/div/.ssh/agenix/id_ed25519" "-o" "StrictHostKeyChecking=accept-new"];
      };
    };

    "VPS2-home" =
      {
        hostname = vps.VPS2.address;
      }
      // mkVpsHomeProfile {
        system = "x86_64-linux";
        configuration = self.homeConfigurations.VPS2;
        sshOpts = vpsPortOpts vps.VPS2 ++ ["-i" "/Users/div/.ssh/agenix/id_ed25519" "-o" "StrictHostKeyChecking=accept-new"];
      };
  };
}
