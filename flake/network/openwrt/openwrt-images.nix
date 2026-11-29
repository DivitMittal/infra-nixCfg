{inputs, ...}: {
  # Split of responsibilities for T1-T640 (the OpenWrt/ImmortalWrt guest VM T1
  # boots — see hosts/nixos/T1/router-vm.nix):
  #   - imagebuilder (this file): produces a minimal bootable base image
  #     with the multi-PPPoE-related packages baked in, so a from-scratch
  #     image is immediately capable offline even before its first nuci
  #     deploy. It does not configure any UCI beyond the upstream
  #     ImageBuilder's own defaults.
  #   - nuci (flake/network/openwrt/openwrt-t1-t640.nix, hosts/openwrt/T1-T640/): all ongoing
  #     declarative UCI config — the multi-PPPoE WAN, mwan3 policy, and the
  #     home LAN address — deployed post-boot the same way R1's
  #     config is (`nix run .#t1-t640-router <target>`). This replaces what
  #     used to be a one-shot `uci-defaults` script baked into the image at
  #     build time. See hosts/README.md's "T1 as an edge router" section.
  #
  # Both astro/nix-openwrt-imagebuilder and its codgician/nix-immortalwrt-imagebuilder
  # fork only support x86_64-linux as the *builder's* host system — the
  # produced images are still for the x86/64 target regardless of what
  # system builds them.
  perSystem = {
    pkgs,
    lib,
    system,
    ...
  }:
    lib.attrsets.optionalAttrs (system == "x86_64-linux") (let
      openwrtCatalogHashes = import ./_openwrt-catalog-hashes.nix;
      # Release feed indexes can change in place after ImageBuilder's cache
      # was generated. Refresh only the verified indexes; package downloads
      # retain their individual checksum verification.
      openwrtFetchurl = args:
        pkgs.fetchurl (
          args
          // lib.optionalAttrs (builtins.hasAttr (args.url or "") openwrtCatalogHashes) {
            hash = openwrtCatalogHashes.${args.url};
          }
        );
      commonArgs = {
        inherit pkgs;
        target = "x86";
        variant = "64";
        profile = "generic";
        # Baked into the image so a fresh boot is immediately capable
        # offline, ahead of the first `nix run .#t1-t640-router` deploy. nuci's
        # `reconcile-apk-world` (hosts/openwrt/T1-T640/modules/reconcile.nix)
        # only reconciles what's declared on top of whatever's already
        # installed — it doesn't need to be the thing that first gets these
        # onto a from-scratch image.
        packages = [
          "kmod-macvlan"
          # No kmod-8021q: current x86 kernels build 802.1q in, and the
          # ImageBuilder has no such package (evaluation fails if listed).
          "mwan3"
          "luci-app-mwan3"
          "kmod-pppoe"
          "ppp-mod-pppoe"
          # Phone USB tethering (hosts/openwrt/T1-T640/modules/network.nix).
          "kmod-usb3"
          "kmod-usb-net-rndis"
          "kmod-usb-net-cdc-ncm"
          "kmod-usb-net-cdc-ether"
          # Cloudflare WARP (hosts/openwrt/T1-T640/modules/warp.nix).
          "kmod-wireguard"
          "wireguard-tools"
        ];

        # The one setting that can't wait for the first nuci deploy: in DMZ
        # mode R0 serves 192.168.1.0/24 on the WAN side, so a stock LAN on
        # 192.168.1.1 would overlap it and break routing on first boot. Must
        # match lanAddress in hosts/openwrt/T1-T640/modules/network.nix.
        files = pkgs.runCommand "t1-t640-image-files" {} ''
          mkdir -p $out/etc/uci-defaults
          cat > $out/etc/uci-defaults/90-lan-address <<'EOF'
          uci set network.lan.ipaddr='192.168.2.1'
          uci set network.lan.netmask='255.255.255.0'
          uci commit network
          EOF
        '';
      };
    in {
      packages = {
        "openwrt-t1-t640-router" = inputs.openwrt-imagebuilder.lib.build (commonArgs
          // {
            release = "25.12.6";
            fetchurl = openwrtFetchurl;
          });
        "immortalwrt-t1-t640-router" = inputs.immortalwrt-imagebuilder.lib.build commonArgs;
      };
    });
}
