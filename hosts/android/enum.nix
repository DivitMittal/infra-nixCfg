# nix-android — declarative Android/GrapheneOS device state over adb, run
# from a controller machine rather than mkCfg's droid class (which builds
# nix-on-droid's on-device Termux/proot environment instead). mkDevice's
# shape (system/modules/lockFile, no hostSpec/class layering) doesn't fit
# mkCfg's configGenerator switch, so it's wired directly here. The typed
# extension modules (extensions.*) come from the nix-android-extensions input.
{
  inputs,
  self,
  withSystem,
  ...
}: let
  extended = system: host: extraModules:
    withSystem system ({pkgs, ...}:
      inputs.nix-android.lib.mkDevice {
        inherit system;
        modules =
          [
            inputs.nix-android-extensions.androidModules.default
            ../../modules/hosts/android/uniclipboard.nix
            (./. + "/${host}/device.nix")
            (./. + "/${host}/extensions.nix")
            {
              _module.args = {
                inherit pkgs;
                flake = {inherit self inputs;};
              };
            }
          ]
          ++ extraModules;
        lockFile = ./. + "/${host}/apps.lock.json";
      });
  e1 = extraModules:
    inputs.nix-android.lib.mkDevice {
      system = "x86_64-linux"; # T2
      modules = [./E1/device.nix] ++ extraModules;
      lockFile = ./E1/apps.lock.json;
    };
in {
  flake.androidConfigurations.M1 = extended "x86_64-darwin" "M1" [];

  # Echo Show 5, plugged into T2 by USB; T2 is its controller.
  flake.androidConfigurations.E1 = e1 [];

  # Boox C69 HD, managed over USB from L1. Confirm its ABI before adding APKs.
  flake.androidConfigurations.B1 = extended "x86_64-darwin" "B1" [];

  perSystem = {
    system,
    pkgs,
    lib,
    ...
  }: let
    deploy = host: let
      prefix = lib.toLower host;
      name = "${prefix}-deploy";
      packages = self.packages.${system};
      tools = {
        M1 = ["android" "ksu" "keyboard" "syncthing" "rexpocket" "enforcedoze" "vector" "titanium" "nexfusion" "morphe" "koreader" "accessibility" "aera-theme"];
        B1 = ["device" "magisk" "keyboard" "syncthing" "koreader"];
        E1 = ["android"];
      };
      toolArg = key: let
        pkg =
          {
            android = "android-rebuild";
            koreader = "${prefix}-koreader-deploy";
          }.${
            key
          } or "${prefix}-${key}";
      in "--tool ${key}=${lib.getExe' packages.${pkg} pkg}";
    in
      pkgs.writeShellApplication {
        inherit name;
        text = ''
          exec ${pkgs.python3}/bin/python3 -B ${./deploy/deploy.py} --device ${host} \
            ${lib.concatMapStringsSep " " toolArg tools.${host}} "$@"
        '';
      };
    devices = map (host: (extended system host []).config.extensions) ["M1" "B1"];
    collect = key: lib.foldl' (acc: device: acc // device.${key}) {} devices;
  in
    lib.mkMerge [
      {
        packages =
          collect "packages"
          // {
            # TWRP settings on E1. Run from T2 while the Show is in recovery.
            e1-twrp = pkgs.writeShellApplication {
              name = "e1-twrp";
              runtimeInputs = [pkgs.android-tools pkgs.python3];
              text = ''
                exec python3 -B ${./E1/recovery/twrp.py} \
                  --manifest ${pkgs.writeText "e1-twrp.json" (builtins.toJSON (import ./E1/recovery/settings.nix))} "$@"
              '';
            };
          };
        checks =
          collect "checks"
          // {
            # The real packs need FLACs that only exist on the controllers, so
            # check M1's manifest with packs built from placeholder audio.
            m1-cucuto =
              (extended system "M1" [
                ({
                  lib,
                  pkgs,
                  flake,
                  ...
                }: {
                  extensions.cucuto.packs =
                    lib.mkForce
                    (import ./M1/cucuto.nix {
                      inherit pkgs flake;
                      placeholderAudio = true;
                    }).packs;
                })
              ]).config.extensions.checks.m1-cucuto;
            android-deploy = pkgs.runCommand "android-deploy-tests" {nativeBuildInputs = [pkgs.python3];} ''
              python3 -B -m unittest discover -s ${./deploy}
              touch "$out"
            '';
            e1-twrp = pkgs.runCommand "e1-twrp-tests" {nativeBuildInputs = [pkgs.python3];} ''
              python3 -B -m unittest discover -s ${./E1/recovery} -p test_twrp.py
              touch "$out"
            '';
            # Compatibility with the former combined keyboard/KernelSU check.
            android-keyboard = pkgs.runCommand "android-keyboard-tests" {} ''
              test -e ${(builtins.head devices).checks.m1-keyboard}
              test -e ${(builtins.head devices).checks.m1-ksu}
              touch "$out"
            '';
          };
      }
      (lib.attrsets.optionalAttrs (system == "x86_64-linux") {
        # E1 can't be snapshotted (no `cmd role` on SDK 25), so this is the only
        # coverage it has off-device: run its real converge engine against a fake
        # Android 7.1 adb. The probe build adds the primitives known to work at
        # SDK 25, so device.nix can grow with them without a live test first.
        checks.android-E1-sdk25 = let
          probe = e1 [
            {
              android.settings.global.stay_on_while_plugged_in = lib.mkDefault "3";
              android.packages.disabled = ["com.amazon.example.bloat"];
            }
          ];
        in
          pkgs.runCommand "android-E1-sdk25" {} ''
            ${pkgs.bash}/bin/bash ${./E1/sdk25-check.sh} ${pkgs.bash}/bin/bash \
              ${(e1 []).converge}/bin/nix-android-converge-E1 \
              ${probe.converge}/bin/nix-android-converge-E1
            touch "$out"
          '';
      })
      (lib.attrsets.optionalAttrs (builtins.elem system ["aarch64-darwin" "x86_64-darwin" "x86_64-linux"]) {
        packages.m1-deploy = deploy "M1";
        packages.b1-deploy = deploy "B1";
        packages.e1-deploy = deploy "E1";
        # aarch64-darwin (ASL1) and x86_64-linux (T2, E1's controller) get the
        # CLI straight from upstream. nix-android's own flake restricts its
        # `systems` to x86_64-linux/aarch64-darwin, so x86_64-darwin (L1) has no
        # upstream package to alias — rebuild the same `writeShellApplication`
        # nix-android defines for itself, pointed at a patched copy of its source
        # (see nixAndroidSrc below), instead.
        packages.android-rebuild =
          if system != "x86_64-darwin"
          then inputs.nix-android.packages.${system}.android-rebuild
          else let
            # The packaged CLI resolves `android-rebuild update`'s update-lock
            # builder as "$NIX_ANDROID_SRC#update-lock" — always against
            # nix-android's own flake, never the caller's — so on x86_64-darwin
            # that lookup fails unless nix-android's flake itself claims the
            # system. Patch just the `systems` list (flake-parts' sole gate on
            # which systems get perSystem outputs) rather than hand-duplicating
            # every packaged script nix-android ships, so `update` and
            # `suggest-sources` keep working if upstream adds more of them.
            # `"aarch64-darwin"` recurs elsewhere in the file (an internal
            # darwin-smoke device), so `0,/re/` restricts the edit to the first
            # match — the `systems` list — instead of a global replace; grep
            # afterwards turns a silent no-op (upstream reformatting that line)
            # into a loud build failure rather than a config that quietly never
            # supports x86_64-darwin.
            #
            # `${inputs.nix-android}` is the raw fetched source tree, not an
            # evaluation with our `nixpkgs.follows = "nixpkgs"` override applied
            # — that follows only rewires nix-android's already-evaluated flake
            # outputs (.lib/.packages/...), so its committed flake.lock still
            # carries its own pinned "nixpkgs_2" node (the top-level `nixpkgs`
            # input; verified via `.nodes.root.inputs.nixpkgs`), which has since
            # moved to a nixos-unstable revision that hard-drops x86_64-darwin.
            # Repoint that one node at nixpkgs-2605 — this repo's own
            # x86_64-darwin-safe branch — instead of snapshotting whatever
            # `inputs.nixpkgs` resolves to today, which would rot the same way.
            nixpkgs2605Node = pkgs.writeText "nixpkgs-2605-node.json" (builtins.toJSON {
              original = {
                type = "github";
                owner = "NixOS";
                repo = "nixpkgs";
                ref = "nixpkgs-26.05-darwin";
              };
              locked = {
                type = "github";
                owner = "NixOS";
                repo = "nixpkgs";
                inherit (inputs."nixpkgs-2605") rev narHash lastModified;
              };
            });
            nixAndroidSrc =
              pkgs.runCommand "nix-android-src-x86_64-darwin" {
                nativeBuildInputs = [pkgs.gnused pkgs.jq];
              } ''
                cp -r ${inputs.nix-android} "$out"
                chmod -R u+w "$out"

                sed -i '0,/"aarch64-darwin"/{s//"aarch64-darwin"\n        "x86_64-darwin"/}' "$out/flake.nix"
                grep -q '"x86_64-darwin"' "$out/flake.nix" || {
                  echo "nix-android systems patch: no match found — upstream flake.nix likely changed" >&2
                  exit 1
                }

                # The lock's "original" must match what flake.nix declares, or
                # Nix considers the lock stale and tries to auto-update it at
                # runtime — which then hard-fails with "Permission denied" since
                # the derivation output has already landed read-only in the
                # store by the time android-rebuild invokes it. Repoint the
                # declared URL to nixpkgs-26.05-darwin too, so it matches the
                # locked/original pair written into flake.lock below.
                grep -q 'nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable"' "$out/flake.nix" || {
                  echo "nix-android nixpkgs.url patch: no match found — upstream flake.nix likely changed" >&2
                  exit 1
                }
                substituteInPlace "$out/flake.nix" --replace-fail \
                  'nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";' \
                  'nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";'

                jq -e '.nodes.nixpkgs_2' "$out/flake.lock" >/dev/null || {
                  echo "nix-android nixpkgs lock patch: node 'nixpkgs_2' not found — upstream flake.lock structure likely changed" >&2
                  exit 1
                }
                jq --slurpfile node ${nixpkgs2605Node} '.nodes.nixpkgs_2 = $node[0]' \
                  "$out/flake.lock" > "$out/flake.lock.tmp"
                mv "$out/flake.lock.tmp" "$out/flake.lock"
              '';
          in
            pkgs.writeShellApplication {
              name = "android-rebuild";
              runtimeInputs = with pkgs; [
                android-tools
                coreutils
                curl
                gawk
                gnugrep
                gnused
                (python3.withPackages (p: [p.protobuf]))
                jq
              ];
              text = ''
                export NIX_ANDROID_SRC=${nixAndroidSrc}
                export NIX_ANDROID_BASH=${pkgs.bash}/bin/bash
                exec "$NIX_ANDROID_BASH" ${nixAndroidSrc}/scripts/android-rebuild.sh "$@"
              '';
            };
      })
    ];
}
