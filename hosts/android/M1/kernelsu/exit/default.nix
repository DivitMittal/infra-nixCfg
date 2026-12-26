# m1_exit: a sing-box TUN that carries every app on the phone, or only the pinned
# ones, without using the Android VPN slot. `egress` picks the provider at run time.
#
# Split of work:
#   sing-box  capture by UID, WireGuard, DNS over TLS inside the tunnel
#   egress    policy rules around it: DNS sent to a LAN resolver still enters the
#             TUN, and app traffic is refused while no tunnel carries it
{
  pkgs,
  split ? import ../../../../../common/egress/split.nix,
}: let
  inherit (pkgs) lib;
  shared = import ../../../../../common/egress {
    inherit lib split;
    platform = "android";
  };
  inherit (shared) providers local4 local6;
  direct = shared.split.direct.android;
  pinnedApps = lib.concatMap (p: shared.split.${p}.android) providers;
  singBox = pkgs.fetchurl {
    url = "https://github.com/SagerNet/sing-box/releases/download/v1.14.8/sing-box-1.14.8-android-arm64.tar.gz";
    sha256 = "47d84ce9f844539fba50d7a7c2560dc3dd32b6ef917aff11e03e62a82f31ffeb";
  };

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
        address = shared.tunAddress;
        auto_route = true;
        strict_route = false;
        # The default stack answers TCP through the kernel. Those replies belong to
        # root, which the UID filter keeps out of the TUN, so they would be lost.
        stack = "gvisor";
        route_exclude_address = local4 ++ local6;
      }
      // capture)
  ];

  # The home router, through T1's subnet route, so .lan works away too.
  base = shared.base {detour = "tailnet";};

  configs = lib.mapAttrs (name: value: pkgs.writeText "m1-exit-${name}.json" (builtins.toJSON value)) (shared.fragments
    // lib.genAttrs (map (p: "mode-${p}") providers) (mode:
      shared.fragments.${mode}
      // {
        inbounds = tun {
          include_uid = [(lib.toInt dnsUid)];
          include_uid_range = [(lib.replaceStrings ["-"] [":"] appUids)];
        };
      })
    // {
      base =
        base
        // {
          outbounds =
            base.outbounds
            ++ [
              {
                type = "direct";
                tag = "tailnet";
                bind_interface = "tailscale0";
              }
            ];
        };
      # Only pinned apps enter the TUN. The rest of the phone is untouched.
      mode-off = {
        inbounds = tun {include_package = pinnedApps;};
        dns.final = "bootstrap";
        route.final = "direct";
      };
    });

  # What the WebUI shows of split.nix.
  splitList = pkgs.writeText "m1-exit-split.json" (builtins.toJSON (lib.mapAttrs (_: exit: {
      inherit (exit) sites;
      apps = exit.android;
    })
    (lib.filterAttrs (_: exit: exit.sites != [] || exit.android != []) shared.split)));

  egress = pkgs.replaceVars ./egress.sh {
    inherit appUids dnsUid;
    providers = lib.concatStringsSep " " providers;
    pinned = lib.concatStringsSep " " shared.pinned;
    routed = lib.concatStringsSep " " shared.routed;
    direct = lib.concatStringsSep " " direct;
    local4 = lib.concatStringsSep " " local4;
    local6 = lib.concatStringsSep " " local6;
  };
in
  assert builtins.all (p: builtins.match "[A-Za-z0-9_]+([.][A-Za-z0-9_]+)+" p != null) (direct ++ pinnedApps);
    pkgs.runCommand "m1-exit.zip" {
      nativeBuildInputs = [pkgs.gnutar pkgs.zip];
      passthru = {inherit configs egress splitList;};
    } ''
      mkdir -p module/config module/webroot
      tar xzf ${singBox} --strip-components=1 --wildcards -C module '*/sing-box'
      cp ${egress} module/egress
      cp ${./service.sh} module/service.sh
      cp ${./uninstall.sh} module/uninstall.sh
      cp ${./module.prop} module/module.prop
      cp ${./customize.sh} module/customize.sh
      cp ${./webui.html} module/webroot/index.html
      cp ${splitList} module/webroot/split.json
      ${lib.concatStrings (lib.mapAttrsToList (name: file: "cp ${file} module/config/${name}.json\n") configs)}
      touch module/skip_mount
      chmod 0755 module/egress module/service.sh module/uninstall.sh module/sing-box
      cd module
      find . -exec touch -t 198001010000 {} +
      zip -X -r "$TMPDIR/module.zip" module.prop customize.sh service.sh uninstall.sh egress sing-box skip_mount config webroot
      cp "$TMPDIR/module.zip" "$out"
    ''
