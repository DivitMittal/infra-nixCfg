{pkgs}: let
  inherit (pkgs) lib;
  apps = import ./apps.nix;
  singBox = pkgs.fetchurl {
    url = "https://github.com/SagerNet/sing-box/releases/download/v1.14.11/sing-box-1.14.11-android-arm64.tar.gz";
    sha256 = "04aa5868820357d39117ae30ac895651338947fa8d4b1c200206ece192258406";
  };
  # sing-box's Clash API dashboard, served offline from the module at
  # http://127.0.0.1:9090/ui. Prebuilt release, no fonts bundled.
  zashboard = pkgs.fetchurl {
    url = "https://github.com/Zephyruso/zashboard/releases/download/v3.30.0/dist-no-fonts.zip";
    hash = "sha256-7HlOfE2vTIOey8ChKS/a97x6bj5KTOKE2ysyN5FFwng=";
  };
  packages = builtins.concatLists (builtins.attrValues apps);
  # Providers with at least one app, in the order service.sh probes them.
  providers = builtins.filter (p: apps.${p} != []) (builtins.attrNames apps);
  subsets = lib.foldr (p: acc: acc ++ map (s: [p] ++ s) acc) [[]] providers;
  # sing-box owns capture (per-package TUN) and per-app selection. The
  # private endpoint fragments in /data/adb/m1-exit supply the peers.
  config = selected:
    builtins.toJSON {
      log.level = "warn";
      inbounds = [
        {
          type = "tun";
          tag = "tun-in";
          interface_name = "m1exit";
          address = ["172.19.0.1/30" "fdfe:dcba:9876::1/126"];
          auto_route = true;
          strict_route = false;
          stack = "mixed";
          include_package = lib.concatMap (p: apps.${p}) selected;
          # LAN, tailnet and link-local stay on Android and Shellscaled routes.
          route_exclude_address = [
            "10.0.0.0/8"
            "100.64.0.0/10"
            "172.16.0.0/12"
            "192.168.0.0/16"
            "169.254.0.0/16"
            "fc00::/7"
            "fe80::/10"
            "fd7a:115c:a1e0::/48"
          ];
        }
      ];
      outbounds = [
        {
          type = "direct";
          tag = "direct";
        }
      ];
      # Loopback only. service.sh adds the secret from the root-only
      # $STATE/api.json, so it never reaches Nix or Git.
      experimental.clash_api = {
        external_controller = "127.0.0.1:9090";
        external_ui = "/data/adb/modules/m1_exit/ui";
      };
      route = {
        auto_detect_interface = true;
        rules =
          map (p: {
            package_name = apps.${p};
            outbound = p;
          })
          selected;
        # Only listed packages enter the TUN, and each matches a rule above.
        final = "direct";
      };
    };
  name = selected: lib.concatStringsSep "+" selected;
  configs = pkgs.linkFarm "m1-exit-configs" (map (s: {
    name = "${name s}.json";
    path = pkgs.writeText "m1-exit-${name s}.json" (config s);
  }) (builtins.filter (s: s != []) subsets));
  service = pkgs.replaceVars ./service.sh {providers = lib.concatStringsSep " " providers;};
in
  assert builtins.length packages == builtins.length (lib.unique packages);
  assert builtins.all (p: builtins.match "[A-Za-z0-9_]+([.][A-Za-z0-9_]+)+" p != null) packages;
    pkgs.runCommand "m1-exit.zip" {nativeBuildInputs = [pkgs.gnutar pkgs.unzip pkgs.zip];} ''
      mkdir -p module/config
      tar xzf ${singBox} --strip-components=1 --wildcards -C module '*/sing-box'
      cp ${service} module/service.sh
      cp ${./module.prop} module/module.prop
      cp ${./customize.sh} module/customize.sh
      cp -L ${configs}/*.json module/config/
      unzip -q ${zashboard} -d "$TMPDIR/ui"
      # Default to daisyUI's pure black theme (AMOLED) in light and dark mode.
      # Only the defaults change; a theme picked in the dashboard still wins.
      substituteInPlace "$TMPDIR"/ui/dist/assets/index-*.js \
        --replace-fail 'Y(`config/default-theme`,`light`)' 'Y(`config/default-theme`,`black`)' \
        --replace-fail 'Y(`config/dark-theme`,`dark`)' 'Y(`config/dark-theme`,`black`)'
      # Pure black surfaces too: daisyUI black keeps base-200/300 dark grey.
      sed -i 's|content="#FFFFFF"|content="#000000"|; s|</head>|<style>[data-theme=black]{--color-base-200:#000;--color-base-300:#000}html,body{background:#000}</style></head>|' "$TMPDIR/ui/dist/index.html"
      grep -q 'content="#000000"' "$TMPDIR/ui/dist/index.html"
      grep -q 'color-base-200:#000' "$TMPDIR/ui/dist/index.html"
      mv "$TMPDIR/ui/dist" module/ui
      cp -r ${./webroot} module/webroot
      chmod -R u+w module
      touch module/skip_mount
      chmod 0755 module/service.sh module/sing-box
      cd module
      find . -exec touch -t 198001010000 {} +
      zip -X -r "$TMPDIR/module.zip" module.prop customize.sh service.sh sing-box skip_mount config ui webroot
      cp "$TMPDIR/module.zip" "$out"
    ''
