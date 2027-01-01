{inputs, ...}: {
  # Split of responsibilities for R1 (the OpenWrt/ImmortalWrt guest VM T1
  # boots — see hosts/nixos/T1/router-vm.nix):
  #   - imagebuilder (this file): produces a minimal bootable base image
  #     with the multi-PPPoE-related packages baked in, so a from-scratch
  #     image is immediately capable offline even before its first nuci
  #     deploy. It does not configure any UCI beyond the upstream
  #     ImageBuilder's own defaults.
  #   - nuci (flake/network/openwrt/openwrt-r1.nix, hosts/openwrt/R1/): all ongoing
  #     declarative UCI config — the multi-PPPoE WAN, mwan3 policy, and the
  #     home LAN address — deployed post-boot
  #     (`nix run .#r1-router <target>`). This replaces what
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
      commonArgs = {
        inherit pkgs;
        target = "x86";
        variant = "64";
        profile = "generic";
        # Baked into the image so a fresh boot is immediately capable
        # offline, ahead of the first `nix run .#r1-router` deploy. nuci's
        # `reconcile-apk-world` (hosts/openwrt/R1/modules/reconcile.nix)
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
          # Phone USB tethering (hosts/openwrt/R1/modules/network.nix).
          "kmod-usb3"
          "kmod-usb-net-rndis"
          "kmod-usb-net-cdc-ncm"
          "kmod-usb-net-cdc-ether"
          # Cloudflare WARP (hosts/openwrt/R1/modules/warp.nix).
          "kmod-wireguard"
          "wireguard-tools"
        ];

        # The one setting that can't wait for the first nuci deploy: in DMZ
        # mode R0 serves 192.168.1.0/24 on the WAN side, so a stock LAN on
        # 192.168.1.1 would overlap it and break routing on first boot. Must
        # match lanAddress in hosts/openwrt/R1/modules/network.nix.
        files = pkgs.runCommand "r1-image-files" {} ''
          mkdir -p $out/etc/uci-defaults
          cat > $out/etc/uci-defaults/90-lan-address <<'EOF'
          uci set network.lan.ipaddr='192.168.2.1'
          uci set network.lan.netmask='255.255.255.0'
          uci commit network
          EOF
        '';
      };

      imagebuilders = {
        openwrt = inputs.openwrt-imagebuilder;
        immortalwrt = inputs.immortalwrt-imagebuilder;
      };

      # OpenWrt rewrites a release's package lists in place, so the hashes the
      # imagebuilders pin stop resolving within days and evaluation, which
      # parses those lists, fails with them. Each <name>.lock.json holds the
      # list entries this image installs instead, so evaluating fetches nothing.
      # Run `nix run .#openwrt-lock` after changing `packages` above, or to
      # move to a newer release.
      router = name: let
        lock = lib.importJSON (./. + "/${name}.lock.json");
        locked = imagebuilders.${name}.lib.extend (_: _: {
          getCachedRelease = _: _: {
            targets.${commonArgs.target}.${commonArgs.variant} = lock.cache;
          };
        });
      in
        locked.build (commonArgs // {inherit (lock) release;});

      # Release keys that sign packages.adb, from apk/ in
      # https://github.com/immortalwrt/keyring (a fork of OpenWrt's keyring).
      signingKeys = lib.mapAttrs (name: key:
        pkgs.writeTextDir "${name}-25.12.pem" ''
          -----BEGIN PUBLIC KEY-----
          ${key}
          -----END PUBLIC KEY-----
        '') {
        openwrt = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAECqruC4JU7pfpnkQuueBaT29I1dFx\nXbc7xYsY5R2+r3Hg3SO3B2QLpMaghA9Uzx/E2PGaNkYe24uPPg/n7Q9Jeg==";
        immortalwrt = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEHWuRPmchzSKwenEyU7Og06A7Fi5s\nkJ2yc3B/0+CboE4Gd2DLuJGdq2E7qX8fqyb2+EJgwmBUadshKA0hET7EjA==";
      };

      lockArgs = pkgs.writeText "openwrt-lock-args.json" (builtins.toJSON {
        inherit (commonArgs) target variant profile packages;
      });

      lockRelease = name: imagebuilder: ''
        lock ${name} ${imagebuilder.lib.latestRelease} ${imagebuilder} \
          ${lib.getExe imagebuilder.packages.${system}.release2nix} ${signingKeys.${name}}
      '';
    in {
      packages = {
        "openwrt-r1-router" = router "openwrt";
        "immortalwrt-r1-router" = router "immortalwrt";

        "openwrt-lock" = pkgs.writeShellApplication {
          name = "openwrt-lock";
          runtimeInputs = [pkgs.apk-tools pkgs.coreutils pkgs.jq pkgs.nix pkgs.prettier];
          text = ''
            export NIX_CONFIG="extra-experimental-features = nix-command"
            export SSL_CERT_FILE="''${SSL_CERT_FILE:-${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt}"
            out=flake/network/openwrt
            if [ ! -d "$out" ]; then
              echo "run this from the root of the repository" >&2
              exit 1
            fi
            work=$(mktemp -d)
            trap 'rm -rf "$work"' EXIT

            lock() {
              local name=$1 release=$2 imagebuilder=$3 release2nix=$4 keys=$5
              local dir="$work/$name" list base hash store_name url file path names
              mkdir -p "$dir"/root/{etc/apk,lib/apk/db}

              "$release2nix" -o "$dir/cache" "$release" ${commonArgs.target}/${commonArgs.variant}
              nix-instantiate --eval --strict --json --expr "
                import ${./_lock.nix} (builtins.fromJSON (builtins.readFile ${lockArgs}) // {
                  lib = import ${inputs.nixpkgs}/lib;
                  imagebuilder = $imagebuilder;
                  cachePath = $dir/cache;
                  release = \"$release\";
                })" > "$dir/lock.json"

              # Every list must carry the release key's signature, and every
              # package must be the one its signed list names: apk fetch copies
              # a package only if it matches. Nix downloads them, because it
              # resumes the transfers OpenWrt's server keeps cutting off.
              jq -c '.cache | .corePackages, .kmods[], .feeds.feeds[]' "$dir/lock.json" > "$dir/lists"
              while read -r list; do
                base=$(jq -r .baseUrl <<< "$list")
                echo "verifying $base" >&2
                rm -rf "$dir"/{signed,verified}
                mkdir "$dir"/{signed,verified}
                jq -r '.baseUrl as $base
                  | (.sourceInfo | [.hash, .name, .url, "packages.adb"]),
                    (.packages[] | ["sha256:" + .sha256, (.filename | gsub("~"; "-")), $base + .filename, .filename])
                  | join(" ")' <<< "$list" > "$dir/files"
                while read -r hash store_name url file; do
                  path=$(nix store prefetch-file --json --expected-hash "$hash" --name "$store_name" "$url" | jq -r .storePath)
                  ln -s "$path" "$dir/signed/$file"
                done < "$dir/files"
                apk verify --keys-dir "$keys" "$dir/signed/packages.adb"
                jq -r '.packages | keys[]' <<< "$list" > "$dir/names"
                mapfile -t names < "$dir/names"
                if [ "''${#names[@]}" -eq 0 ]; then continue; fi
                apk fetch --quiet --root "$dir/root" --arch x86_64 --keys-dir "$keys" \
                  --repositories-file /dev/null --no-cache --repository "$dir/signed/packages.adb" \
                  --output "$dir/verified" "''${names[@]}"
              done < "$dir/lists"

              jq --sort-keys . "$dir/lock.json" | prettier --parser json > "$dir/formatted.json"
              cp --no-preserve=mode "$dir/formatted.json" "$out/$name.lock.json"
              echo "locked $name $release" >&2
            }

            ${lib.concatStrings (lib.mapAttrsToList lockRelease imagebuilders)}
          '';
        };
      };
    });
}
