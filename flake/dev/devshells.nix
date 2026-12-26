{
  inputs,
  lib,
  self,
  ...
}: let
  customLib = import ../../lib/custom.nix {inherit lib;};
in {
  imports = [inputs.devshell.flakeModule];

  perSystem = {
    pkgs,
    config,
    system,
    ...
  }: let
    # The rest of the DivitMittal-authored inputs are pinned in .tack/pins.toml.
    myFlakeInputs = lib.concatStringsSep " " [
      "infra-nixCfg-secrets"
      "Vim-Cfg"
      "Emacs-Cfg"
      "brew-nix"
    ];
    apm = customLib.mkApmBin pkgs;
    uci = pkgs.callPackage "${inputs.openwrt-nix}/nix" {};
    # Intel Macs track the 26.05 pin (unstable dropped dix there, and its
    # rustc is too old for nixploit), so pair it with a current stable Rust
    # from rust-overlay instead of dropping tools.
    isIntelDarwin = system == "x86_64-darwin";
    operatorPkgs =
      if isIntelDarwin
      then inputs.nixpkgs-2605.legacyPackages.${system}
      else pkgs;
    operatorRustPlatform =
      if isIntelDarwin
      then let
        toolchain = (inputs.rust-overlay.lib.mkRustBin {} operatorPkgs).stable.latest.minimal;
      in
        operatorPkgs.makeRustPlatform {
          cargo = toolchain;
          rustc = toolchain;
        }
      else operatorPkgs.rustPlatform;
    operatorTools = import ../../pkgs/operator-tools.nix {
      pkgs = operatorPkgs;
      rustPlatform = operatorRustPlatform;
    };

    # forward / unforward / deploy commands for a nix-on-droid host reached over
    # ADB-forwarded SSH; pairs with the `<host>-adb` nodes in hosts/deploy.nix.
    mkAdbDeployCommands = {
      host,
      localPort,
      remotePort,
    }: let
      cmd = lib.toLower host;
      local = toString localPort;
      remote = toString remotePort;
    in [
      {
        name = "${cmd}-adb-forward";
        help = "Forward local SSH port ${local} to ${host} nix-on-droid sshd over ADB";
        command = ''
          set -eu

          authorized_devices=$(adb devices | sed '1d' | awk '$2 == "device" {print $1}')
          adb_target=""

          if [ -n "''${ANDROID_SERIAL:-}" ]; then
            if ! printf '%s\n' "$authorized_devices" | grep -Fxq "$ANDROID_SERIAL"; then
              echo "ANDROID_SERIAL=$ANDROID_SERIAL is not an authorized ADB device." >&2
              adb devices >&2
              exit 1
            fi
            adb_target="-s $ANDROID_SERIAL"
          else
            device_count=$(printf '%s\n' "$authorized_devices" | grep -c . || true)
            if [ "$device_count" -eq 0 ]; then
              echo "No authorized ADB devices found." >&2
              adb devices >&2
              exit 1
            elif [ "$device_count" -gt 1 ]; then
              echo "Multiple authorized ADB devices found; set ANDROID_SERIAL to select ${host}." >&2
              adb devices >&2
              exit 1
            fi
          fi

          adb $adb_target forward tcp:${local} tcp:${remote}
          echo "Forwarded local tcp:${local} to ${host} tcp:${remote} over ADB."
          echo "Next: ssh ${host}-adb true"
          echo "Then: deploy .#${host}-adb --dry-activate"
        '';
        category = "hosts";
      }
      {
        name = "${cmd}-adb-unforward";
        help = "Remove the ${host} ADB SSH port forward";
        command = "adb forward --remove tcp:${local}";
        category = "hosts";
      }
      {
        name = "deploy-${cmd}-adb";
        help = "Forward ${host} SSH over ADB, verify SSH, then deploy .#${host}-adb";
        command = ''
          set -eu

          ${cmd}-adb-forward
          ssh ${host}-adb true
          deploy .#${host}-adb "$@"
        '';
        category = "hosts";
      }
    ];
  in {
    devshells.nix-tools = {
      devshell = {
        name = "infra-nix-tools";
        packages =
          [operatorPkgs.nh operatorPkgs.dix]
          ++ lib.attrValues operatorTools;
      };
    };

    devshells.default = {
      devshell = rec {
        name = "infra-nixCfg";
        motd = "{202}Welcome to {91}${name} {202}devshell!{reset} \n $(menu)";
        startup = {
          git-hooks.text = ''
            ${config.pre-commit.installationScript}
          '';
          apm-init.text = customLib.mkApmInit pkgs apm;
        };
        packages =
          lib.attrsets.attrValues {
            inherit
              (pkgs)
              ### LSPs & Formatters
              ## Nix
              nixd
              alejandra
              ## Kdl
              kdlfmt
              ## Shell
              shfmt
              ### Nix Tools
              # nix-visualize # (handled by GitHub Actions CI workflow)
              nvfetcher
              nixos-anywhere
              ### Android Tools
              android-tools
              ;
            ## AI context
            inherit apm;
          }
          ++ [
            # Intel Macs: deploy-rs's flake follows unstable, which no longer evaluates there
            (
              if isIntelDarwin
              then pkgs.deploy-rs
              else inputs.deploy-rs.packages.${pkgs.stdenvNoCC.hostPlatform.system}.default
            ) # Deploy-rs for remote deployment
            (
              # 26.05 still has tack 1.0, which predates the 2.0 lock and resolver
              # in .tack, so Intel Macs build unstable's recipe.
              if isIntelDarwin
              then operatorPkgs.callPackage "${inputs.nixpkgs}/pkgs/by-name/ta/tack/package.nix" {rustPlatform = operatorRustPlatform;}
              else pkgs.tack
            )
            uci.nuci
          ];
      };
      commands =
        [
          {
            name = "bootstrap";
            help = "First-time setup for this machine; pass 'host' (default) or 'home'";
            command = "${self}/utils/bootstrap.sh \"$@\"";
            category = "bootstrap";
          }
          {
            name = "hms";
            help = "Rebuilds & switches the home-manager configuration (pass flags like -v --show-trace --impure)";
            command = "${self}/utils/home_rebuild.sh \"$@\"";
            category = "home-manager";
          }
          {
            name = "hts";
            help = "Rebuilds & switches the host configuration (pass flags like -v --show-trace --impure)";
            command = "${self}/utils/hosts_rebuild.sh \"$@\"";
            category = "hosts";
          }
          {
            name = "bootstrap-remote";
            help = "Remote first-install bootstrap for any NixOS host with nixos-anywhere";
            command = "${self}/utils/bootstrap_remote.sh \"$@\"";
            category = "bootstrap";
          }
          {
            name = "win-deploy";
            help = "Deploy a Windows host's NixOS-WSL distro and nix-win config: win-deploy L2 [--wsl-only|--win-only|--build]";
            command = "${self}/utils/win_deploy.sh \"$@\"";
            category = "hosts";
          }
          {
            name = "deploy-host";
            help = "Switch T2 or T3 with deploy-rs and publish its host card on L1";
            command = "bash ${self}/utils/deploy_host.sh \"$@\"";
            category = "hosts";
          }
          {
            name = "deploy-home";
            help = "Deploy a remote standalone Home Manager profile: deploy-home VPS1 [deploy-rs flags]";
            command = "${self}/utils/deploy_home.sh \"$@\"";
            category = "home-manager";
          }
          {
            name = "android-rebuild";
            help = "Runs the pinned nix-android CLI (plan/switch/status/... --flake .#M1 --serial SERIAL)";
            command = "${self}/utils/android_rebuild.sh \"$@\"";
            category = "hosts";
          }
        ]
        ++ mkAdbDeployCommands {
          host = "M1";
          localPort = 18022;
          remotePort = 8022;
        }
        ++ [
          {
            name = "android-sources-update";
            help = "Refresh pinned Android release sources without deploying to a device";
            command = ''
              REPO_ROOT="''${DEVSHELL_ROOT:-$(git rev-parse --show-toplevel)}"
              SOURCES="$REPO_ROOT/hosts/android/_sources"
              nvfetcher build \
                -c "$REPO_ROOT/hosts/android/nvfetcher.toml" \
                -o "$SOURCES" "$@" || exit $?
              if [ -f "$SOURCES/generated.nix" ] && [ -f "$SOURCES/generated.json" ]; then
                cd "$REPO_ROOT" || exit $?
                # Deadnix removes unused fetchers after Alejandra's first pass.
                nix fmt -- hosts/android/_sources/generated.nix hosts/android/_sources/generated.json &&
                  nix fmt -- hosts/android/_sources/generated.nix
              fi
            '';
            category = "packages";
          }
          {
            name = "pkgs-update";
            help = "Update all custom package sources (pkgs/_sources/generated.nix) via nvfetcher";
            command = ''
              REPO_ROOT="''${DEVSHELL_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
              # GitHub auth comes from ~/.netrc (agenix secret, common/home/age.nix)
              if ! grep -qs '^machine github.com' "$HOME/.netrc"; then
                echo "Warning: no github.com entry in ~/.netrc, you may hit rate limits. Add one with: agenix -e netrc.age (infra-nixCfg-secrets)"
              fi
              # Use the devshell's nvfetcher (flake-pinned nixpkgs) rather than
              # `nix run nixpkgs#nvfetcher`: registry nixpkgs-unstable has dropped x86_64-darwin.
              nvfetcher build \
                -c "$REPO_ROOT/pkgs/nvfetcher.toml" \
                -o "$REPO_ROOT/pkgs/_sources" \
                "$@" || exit $?
              # The pre-commit hook rejects unformatted files, which used to fail the
              # weekly workflow's commit. Deadnix removes unused fetchers after
              # Alejandra's first pass, hence the second run.
              cd "$REPO_ROOT" || exit $?
              nix fmt -- pkgs/_sources/generated.nix pkgs/_sources/generated.json &&
                nix fmt -- pkgs/_sources/generated.nix
            '';
            category = "packages";
          }
          {
            name = "nfu";
            help = "Update all flake inputs and tack pins, including nixpkgs (triggers full rebuild chain)";
            command = ''
              nix flake update "$@" || exit $?
              # Named inputs live in flake.lock only, so leave the pins alone then.
              [ "$#" -gt 0 ] || tack update
            '';
            category = "nix";
          }
          {
            name = "nfu-mine";
            help = "Update only DivitMittal-authored inputs — skips nixpkgs to avoid rebuild chain";
            command = "nix flake update ${myFlakeInputs} && tack update";
            category = "nix";
          }
          {
            name = "unit-tests";
            help = "Run the Nix test suites (tests/*.nix) for this system with nix-unit";
            command = ''
              REPO_ROOT="''${DEVSHELL_ROOT:-$(git rev-parse --show-toplevel)}"
              ${pkgs.nix-unit}/bin/nix-unit --flake "$REPO_ROOT#tests.systems.${system}" "$@"
            '';
            category = "nix";
          }
          (lib.mkIf
            pkgs.stdenvNoCC.hostPlatform.isDarwin
            {
              name = "apps-backup";
              help = "Backup installed applications";
              command = "${self}/utils/apps_backup.sh \"$@\"";
              category = "misc";
            })
        ];
    };
  };
}
