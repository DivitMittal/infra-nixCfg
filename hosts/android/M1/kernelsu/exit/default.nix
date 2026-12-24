# m1_exit: a sing-box TUN that carries every app on the phone, or only the pinned
# ones, without using the Android VPN slot. `egress` picks the provider at run time.
#
# Split of work:
#   sing-box  capture by UID, WireGuard, DNS over TLS inside the tunnel
#   egress    policy rules around it: DNS sent to a LAN resolver still enters the
#             TUN, and app traffic is refused while no tunnel carries it
{pkgs}: let
  inherit (pkgs) lib;
  apps = import ./apps.nix;
  providers = ["mullvad" "proton" "warp"];
  pinned = lib.concatMap (p: apps.${p}) providers;
  packages = apps.direct ++ pinned;
  singBox = pkgs.fetchurl {
    url = "https://github.com/SagerNet/sing-box/releases/download/v1.14.8/sing-box-1.14.8-android-arm64.tar.gz";
    sha256 = "47d84ce9f844539fba50d7a7c2560dc3dd32b6ef917aff11e03e62a82f31ffeb";
  };

  # Stay on Android's, Shellscaled's and the LAN's own routes.
  local4 = ["10.0.0.0/8" "100.64.0.0/10" "169.254.0.0/16" "172.16.0.0/12" "192.168.0.0/16" "224.0.0.0/3"];
  local6 = ["fc00::/7" "fe80::/10" "ff00::/8"];
  # App UIDs of user 0, SDK sandboxes and isolated processes included. System UIDs
  # stay out: carrier services (Wi-Fi calling, MMS) must reach the carrier directly.
  # tailscaled, netd and sing-box itself are root. netd sends DNS as UID 1051.
  appUids = "10000-99999";
  dnsUid = "1051";

  tun = capture: [
    ({
        type = "tun";
        tag = "tun-in";
        interface_name = "m1exit";
        address = ["172.19.0.1/30" "fdfe:dcba:9876::1/126"];
        auto_route = true;
        strict_route = false;
        route_exclude_address = local4 ++ local6;
      }
      // capture)
  ];

  # sing-box merges its -c files: objects by key, lists by appending.
  configs = lib.mapAttrs (name: value: pkgs.writeText "m1-exit-${name}.json" (builtins.toJSON value)) ({
      base = {
        log.level = "warn";
        dns = {
          servers = [
            # Only looks up a provider's endpoint when its profile names a host.
            {
              type = "udp";
              tag = "bootstrap";
              server = "1.1.1.1";
            }
            # The home router, through T1's subnet route, so .lan works away too.
            {
              type = "udp";
              tag = "home";
              server = "192.168.2.1";
              detour = "tailnet";
            }
          ];
          rules = [
            {
              domain_suffix = ["lan" "lab.qezta.com"];
              server = "home";
            }
          ];
        };
        outbounds = [
          {
            type = "direct";
            tag = "direct";
          }
          {
            type = "direct";
            tag = "tailnet";
            bind_interface = "tailscale0";
          }
        ];
        route = {
          auto_detect_interface = true;
          default_domain_resolver = "bootstrap";
          rules = [
            {
              port = 53;
              action = "hijack-dns";
            }
          ];
        };
      };
      # Only pinned apps enter the TUN. The rest of the phone is untouched.
      mode-off = {
        inbounds = tun {include_package = pinned;};
        dns.final = "bootstrap";
        route.final = "direct";
      };
    }
    // lib.listToAttrs (lib.concatMap (p: [
        (lib.nameValuePair "mode-${p}" {
          inbounds = tun {
            include_uid = [(lib.toInt dnsUid)];
            include_uid_range = [(lib.replaceStrings ["-"] [":"] appUids)];
          };
          dns = {
            servers = [
              {
                type = "tls";
                tag = "tunnel";
                server = "1.1.1.1";
                detour = p;
              }
            ];
            final = "tunnel";
          };
          route.final = p;
        })
        (lib.nameValuePair "pin-${p}" {
          route.rules = lib.optional (apps.${p} != []) {
            package_name = apps.${p};
            outbound = p;
          };
        })
      ])
      providers));

  egress = pkgs.replaceVars ./egress.sh {
    inherit appUids dnsUid;
    providers = lib.concatStringsSep " " providers;
    pinned = lib.concatStringsSep " " (lib.filter (p: apps.${p} != []) providers);
    direct = lib.concatStringsSep " " apps.direct;
    local4 = lib.concatStringsSep " " local4;
    local6 = lib.concatStringsSep " " local6;
  };
in
  assert lib.attrNames apps == lib.sort lib.lessThan (["direct"] ++ providers);
  assert builtins.length packages == builtins.length (lib.unique packages);
  assert builtins.all (p: builtins.match "[A-Za-z0-9_]+([.][A-Za-z0-9_]+)+" p != null) packages;
    pkgs.runCommand "m1-exit.zip" {
      nativeBuildInputs = [pkgs.gnutar pkgs.zip];
      passthru = {inherit configs egress;};
    } ''
      mkdir -p module/config
      tar xzf ${singBox} --strip-components=1 --wildcards -C module '*/sing-box'
      cp ${egress} module/egress
      cp ${./service.sh} module/service.sh
      cp ${./uninstall.sh} module/uninstall.sh
      cp ${./module.prop} module/module.prop
      cp ${./customize.sh} module/customize.sh
      ${lib.concatStrings (lib.mapAttrsToList (name: file: "cp ${file} module/config/${name}.json\n") configs)}
      touch module/skip_mount
      chmod 0755 module/egress module/service.sh module/uninstall.sh module/sing-box
      cd module
      find . -exec touch -t 198001010000 {} +
      zip -X -r "$TMPDIR/module.zip" module.prop customize.sh service.sh uninstall.sh egress sing-box skip_mount config
      cp "$TMPDIR/module.zip" "$out"
    ''
