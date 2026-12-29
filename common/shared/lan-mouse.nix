## Shared Lan Mouse desk topology option layer, consumed by Home Manager
## (home/tools/hid/lan-mouse.nix), nix-win (hosts/win/L2/lan-mouse.nix),
## and flake outputs (flake/network/lan-mouse.nix).
{
  config,
  lib,
  ...
}: let
  cfg = config.shared.lanMouse;

  positionToEdge = {
    left = "west";
    right = "east";
    top = "north";
    bottom = "south";
  };

  edgesFor = hostName:
    lib.unique (map (pos: positionToEdge.${pos}) (lib.attrValues (cfg.layout.${hostName} or {})));

  settingsFor = hostName: {
    inherit (cfg) port;
    release_bind = cfg.releaseBind;
    authorized_fingerprints =
      lib.mapAttrs' (name: peer: lib.nameValuePair peer.fingerprint name)
      (lib.filterAttrs (name: _: name != hostName) (lib.optionalAttrs (builtins.hasAttr hostName cfg.peers) cfg.peers));
    clients = lib.mapAttrsToList (name: position: {
      inherit position;
      ips = [cfg.peers.${name}.ip];
      inherit (cfg) port;
      activate_on_startup = true;
    }) (cfg.layout.${hostName} or {});
  };
in {
  options.shared.lanMouse = {
    port = lib.mkOption {
      type = lib.types.port;
      default = 4242;
      description = "Port used by Lan Mouse peers.";
    };

    releaseBind = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["KeyLeftCtrl" "KeyLeftShift" "KeyEsc"];
      description = "Keybind to release pointer capture.";
    };

    peers = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          ip = lib.mkOption {
            type = lib.types.str;
            description = "Peer LAN IP address.";
          };
          fingerprint = lib.mkOption {
            type = lib.types.str;
            description = "Peer TLS certificate SHA-256 fingerprint.";
          };
        };
      });
      description = "Lan Mouse desk peers keyed by hostName.";
    };

    layout = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.str);
      description = "Directional edge layout per hostName.";
    };

    settingsFor = lib.mkOption {
      type = lib.types.functionTo (lib.types.attrsOf lib.types.anything);
      readOnly = true;
      description = "Build Lan Mouse TOML settings attrset for a hostName.";
    };

    edgesFor = lib.mkOption {
      type = lib.types.functionTo (lib.types.listOf lib.types.str);
      readOnly = true;
      description = "Map a hostName's Lan Mouse layout positions to TLTR-userspace directions (west/east/north/south).";
    };

    configurations = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
      readOnly = true;
      description = "Rendered Lan Mouse settings for every host in layout.";
    };

    windows = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      description = "Windows host specs (config, executable, scheduled task).";
    };
  };

  config.shared.lanMouse = {
    # L1 is the centre of the desk: Windows L2 above, T2 to the left.
    peers = {
      L1 = {
        ip = "192.168.2.4";
        fingerprint = "39:83:26:06:c5:f3:0f:23:13:cb:88:bb:35:0d:4a:6a:40:39:3b:2b:e2:df:24:8f:71:28:73:e4:33:07:2b:b3";
      };
      L2 = {
        ip = "192.168.2.6";
        fingerprint = "aa:34:ca:23:22:65:87:2d:be:f7:e4:8b:d1:af:a8:a0:f9:c5:75:7c:f3:35:43:c9:9d:31:84:87:f7:f5:38:63";
      };
      T2 = {
        ip = "192.168.2.171";
        fingerprint = "86:f9:18:a1:0a:da:f6:d1:45:eb:f9:0f:ed:95:89:5c:31:66:90:6c:13:b0:fe:d6:7b:bf:3d:10:32:7b:55:44";
      };
    };

    layout = {
      L1 = {
        L2 = "top";
        T2 = "left";
      };
      L2 = {L1 = "bottom";};
      T2 = {L1 = "right";};
    };

    inherit settingsFor edgesFor;
    configurations = lib.mapAttrs (name: _: settingsFor name) cfg.layout;

    windows = {
      L2 = {
        config = settingsFor "L2";
        # Relative to %USERPROFILE%; installed by nix-win (hosts/win/L2/lan-mouse.nix).
        executable = "AppData\\Local\\lan-mouse\\bin\\lan-mouse.exe";
        task = {
          name = "Lan Mouse";
          runLevel = "Limited";
          restartCount = 3;
          restartIntervalMinutes = 1;
        };
      };
    };
  };
}
