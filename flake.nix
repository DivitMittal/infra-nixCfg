{
  description = "infra-nixCfg's flake";

  outputs = {nixpkgs, ...} @ inputs: let
    inherit (inputs.flake-parts.lib) mkFlake;
    # Per-system nixpkgs source — pick the 26.05-darwin branch on x86_64-darwin
    # (the only system NixOS 26.11 dropped), else fall back to nixpkgs-unstable.
    specialArgs.lib = nixpkgs.lib.extend (final: _: {
      custom = import ./lib/custom.nix {lib = final;};
    });
  in
    mkFlake {inherit inputs specialArgs;} ({
      inputs,
      lib,
      self,
      ...
    }: {
      systems = import inputs.systems;
      perSystem = {system, ...}: {
        # Note: We use non-memoized pkgs here instead of the memoized version
        # (inputs.nixpkgs.legacyPackages.${system}) because we need to apply
        # custom config options and overlays. While this means pkgs is re-evaluated
        # for each system, it's necessary to get our custom configuration.
        # The memoized version would not include our overlays and config settings.
        #
        # Trade-off: Slightly longer evaluation time vs. ability to customize pkgs
        _module.args.pkgs =
          import (
            if system == "x86_64-darwin"
            then inputs."nixpkgs-2605"
            else inputs.nixpkgs
          ) {
            inherit system;
            config = let
              inherit (lib) mkDefault;
            in {
              allowUnfree = mkDefault true;
              allowBroken = mkDefault false;
              allowUnsupportedSystem = mkDefault false;
              checkMeta = mkDefault false;
              # warnUndeclaredOptions is intentionally left at its nixpkgs default
              # (false). Turning it on produces permanent false-positive noise:
              # `permittedInsecurePackages` is read by check-meta.nix but never
              # declared in nixpkgs' schema, and `_undeclared` itself gets
              # re-emitted by the freeformType merge on every evaluation where
              # any undeclared option exists.
              #
              # openclaw is marked insecure as a whole (LLM-driven, full system
              # access by default); used deliberately via ai-nixCfg on ASL1.
              # Pinned to the exact version so a new one needs re-approval.
              permittedInsecurePackages = mkDefault ["openclaw-2026.6.5"];
            };
            overlays = lib.attrsets.attrValues {
              inherit (self.outputs.overlays) default;
            };
          };
      };
      imports = [
        (inputs.import-tree ./flake)
        ./home
        ./hosts
        ./modules
        ./overlays
        ./templates
      ];
    });

  inputs = {
    nixvirt = {
      url = "github:AshleyYakeley/NixVirt/b9489f0e4b1cef1d5fe5dcc48f705c1cdfc9e7a8";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ### nixpkgs (from most unstable to stable)
    #nixpkgs-staging.url = "github:nixos/nixpkgs/staging";
    nixpkgs-master.url = "github:nixos/nixpkgs/master";
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    "nixpkgs-2605".url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    #nixpkgs-darwin.url = "github:nixos/nixpkgs/nixpkgs-25.11-darwin";
    ## Nix User Repository (NUR)
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ## nixpkgs indexed
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deferred-apps = {
      # Pinned: later launchers need bash 4, but macOS runs /bin/sh scripts with
      # bash 3.2, so the first launch of every deferred CLI fails there.
      url = "github:WitteShadovv/deferred-apps/071e17a0133f2c054617f1b35e8d3e1b64203b4c";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ## import-tree
    import-tree.url = "github:vic/import-tree";

    ## flake helpers
    # Pinned: upstream dropped x86_64-darwin (L1) in c29398b5; a relock would
    # silently strip L1 outputs from every input that follows this.
    systems.url = "github:nix-systems/default/da67096a3b9bf56a91d16901293e51ba5b49a27e";
    flake-utils = {
      url = "github:numtide/flake-utils";
      inputs.systems.follows = "systems";
    };
    flake-compat = {
      url = "github:edolstra/flake-compat";
      flake = false;
    };
    direnv-instant = {
      url = "github:Mic92/direnv-instant";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
      };
    };

    ## flake-parts
    flake-parts.url = "github:hercules-ci/flake-parts";
    devshell = {
      url = "github:numtide/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    actions-nix = {
      url = "github:nialov/actions.nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        git-hooks.follows = "git-hooks";
      };
    };

    ## Secrets
    agenix = {
      url = "github:ryantm/agenix";
      # Upstream only declares nixpkgs now; the old home-manager/darwin/systems
      # follows warn on every eval.
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ragenix = {
      url = "github:yaxitech/ragenix";
      inputs = {
        agenix.follows = "agenix";
        nixpkgs.follows = "nixpkgs";
        flake-utils.follows = "flake-utils";
      };
    };
    secrets = {
      url = "git+ssh://git@github.com/DivitMittal/secrets.git?ref=master";
      #url = "path:/Users/div/Projects/Cfgs/secrets";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        devshell.follows = "devshell";
        agenix.follows = "agenix";
        ragenix.follows = "ragenix";
        actions-nix.follows = "actions-nix";
        git-hooks.follows = "git-hooks";
      };
    };

    ## Editors
    Vim-Cfg = {
      url = "github:DivitMittal/Vim-Cfg";
      #url = "path:/Users/div/Projects/Cfgs/Vim-Cfg";
      flake = false;
    };
    nvchad4nix = {
      url = "github:nix-community/nix4nvchad";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        nvchad-starter.follows = "Vim-Cfg";
      };
    };
    Emacs-Cfg = {
      url = "github:DivitMittal/emacs-cfg";
      #url = "path:/Users/div/Projects/Cfgs/Emacs-Cfg";
      flake = false;
    };
    nix-doom-emacs-unstraightened = {
      url = "github:marienz/nix-doom-emacs-unstraightened";
      # No systems input anymore; following it only produces an eval warning.
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ## Terminal Emulator
    term-nixCfg = {
      url = "github:DivitMittal/term-nixCfg";
      #url = "git+file:///Users/div/Projects/Cfgs/term-nixCfg";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
        import-tree.follows = "import-tree";
      };
    };

    ## Firefox
    firefox-nixCfg = {
      url = "github:DivitMittal/firefox-nixCfg";
      #url = "path:/Users/div/Projects/Cfgs/firefox-nixCfg";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
        nix-win.follows = "nix-win";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };

    ## AI
    ai-nixCfg = {
      url = "github:DivitMittal/ai-nixCfg";
      #url = "git+file:///Users/div/Projects/Cfgs/ai-nixCfg";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };

    ## Quant / algo trading
    quant-nixCfg = {
      # Private repo: github: tarballs 404 anonymously, so fetch over SSH
      # (CI's ssh-agent carries a key with access).
      url = "git+ssh://git@github.com/DivitMittal/quant-nixCfg.git?ref=main";
      #url = "git+file:///Users/div/Projects/Cfgs/quant-nixCfg";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
      };
    };

    ## Spicetify
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      # 26.05: its HM module reads self.legacyPackages, and unstable no longer
      # evaluates on x86_64-darwin (L1)
      inputs.nixpkgs.follows = "nixpkgs-2605";
      inputs.systems.follows = "systems";
    };

    ## TidalCycles
    tidalcycles-nix = {
      url = "github:DivitMittal/tidalcycles-nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };

    ### Infra
    ## ssh divit@qezta.com terminal portfolio, run on T3's k3s as an OCI image
    ## The Qezta repos are private: git+ssh, like `secrets`.
    qezta-ssh = {
      url = "git+ssh://git@github.com/Qezta/ssh.git?ref=main";
      #url = "git+file:///Users/div/Projects/qezta/ssh";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        "nixpkgs-2605".follows = "nixpkgs-2605";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        import-tree.follows = "import-tree";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };
    ## Typed Kubernetes resources for T3's k3s apps (modules/hosts/nixos/k3s-apps.nix).
    ## Used as a library through nixidy.lib.mkEnv; k3s applies the output, not Argo CD.
    nixidy = {
      url = "github:arnarg/nixidy";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-utils.follows = "flake-utils";
      };
    };
    # Marketing site. No package output; T3 builds adapter-static itself.
    qezta-site = {
      url = "git+ssh://git@github.com/Qezta/site.git?ref=main";
      flake = false;
    };
    # Static portfolio mirror with the chat route omitted.
    divit-ipfs = {
      url = "git+ssh://git@github.com/Qezta/divit.git?ref=main&rev=c485ae8ce2b5e56faf2b2731fbc2498997d2cb87";
      flake = false;
    };
    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        utils.follows = "flake-utils";
        flake-compat.follows = "flake-compat";
      };
    };
    ## NixOS
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ## OpenWrt/ImmortalWrt image builders (Nix-native wrappers around the
    ## upstream binary ImageBuilder, x86_64-linux only — see flake/network/openwrt/openwrt-images.nix)
    openwrt-imagebuilder = {
      url = "github:astro/nix-openwrt-imagebuilder";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    immortalwrt-imagebuilder = {
      url = "github:codgician/nix-immortalwrt-imagebuilder";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-wsl = {
      url = "github:nix-community/nixos-wsl/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    system-manager = {
      url = "github:numtide/system-manager";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-compat.follows = "flake-compat";
        userborn.inputs = {
          flake-parts.follows = "flake-parts";
          pre-commit-hooks-nix.follows = "git-hooks";
          systems.follows = "systems";
        };
      };
    };
    nixos-hardware.url = "github:nixos/nixos-hardware/master";
    nixos-apple-silicon = {
      url = "github:nix-community/nixos-apple-silicon";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ## OpenWrt UCI compiler and safe SSH deployer
    openwrt-nix = {
      url = "github:lonerOrz/openwrt-nix";
      flake = false;
    };
    ## Terraform config generator, used for the S1 switch (Nix instead of HCL)
    terranix = {
      url = "github:terranix/terranix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
      };
    };
    ## Android
    nix-on-droid = {
      url = "github:nix-community/nix-on-droid";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
    # Termux Launcher's fork, tracking the app's bundled bootstrap (com.termux.launcher.nix edition)
    nix-on-droid-launcher = {
      url = "github:PickleHik3/nix-on-droid/launcher-nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
    android-kvm = {
      url = "github:DivitMittal/android-kvm";
      #url = "path:/Users/div/Projects/hid/android-kvm";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        import-tree.follows = "import-tree";
      };
    };
    ## declarative Android/GrapheneOS device state over adb (apps, permissions,
    ## settings) from a controller machine — complements nix-on-droid, which
    ## manages the Termux/proot environment on-device instead
    nix-android = {
      url = "github:devindudeman/nix-android";
      inputs = {
        # M1/B1 are controlled from L1 (x86_64-darwin), which nixpkgs 26.11 dropped.
        nixpkgs.follows = "nixpkgs-2605";
        flake-parts.follows = "flake-parts";
      };
    };
    ## Typed extension modules and Python reconcilers for nix-android devices
    ## (KOReader, keyboard, KernelSU, app prefs); hosts/android only sets values.
    nix-android-extensions = {
      url = "github:DivitMittal/nix-android-extensions";
      #url = "path:/Users/div/Projects/Cfgs/nix-android-extensions";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        "nixpkgs-2605".follows = "nixpkgs-2605";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        import-tree.follows = "import-tree";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };

    lan-mouse = {
      url = "github:feschber/lan-mouse";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    areofyl-fetch = {
      url = "github:areofyl/fetch";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ## Windows
    ## nix-darwin-style declarative config for Windows hosts (L1/L2's Windows
    ## boot slot), evaluated inside WSL and applied via Scoop/WinGet/DSC v3.
    ## EXPERIMENTAL — single-maintainer, pre-1.0, no releases as of migration.
    ## Replaces DivitMittal/playbooks-4-windows (Ansible), which is being
    ## decommissioned. Hosts are reached over OpenSSH with the home-lab key.
    nix-win = {
      # Both host configs and firefox-nixCfg use the win.* module API.
      url = "github:jacobbrugh/nix-win/2507b659e15e84f5ac3b48396042e46a766b6634";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ## Theming — cyberpunk palette wired via lib/palette.nix
    stylix = {
      url = "github:danth/stylix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        nur.follows = "nur";
        systems.follows = "systems";
      };
    };

    ## Home-Manager
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ## Rex terminal multiplexer: official prebuilt preview flake, pinned to an
    ## immutable release (preview.tar.gz is a moving alias). Bump by editing
    ## the version here and relocking `rex`.
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/preview/0.1.0-preview.25.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ### macOS
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ## Bootstraps brew on x86_64-darwin, where the official installer refuses to run
    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";
    ## Declarative homebrew setup (via home-manager)
    home-manager-brew = {
      url = "github:koalalorenzo/home-manager-brew";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    brew-nix = {
      url = "github:BatteredBunny/brew-nix";
      #url = "github:DivitMittal/brew-nix/fix/7zip-26-dangerous-links";
      #url = "path:/Users/div/Developer/Forks/brew-nix";
      inputs = {
        brew-api.follows = "brew-api";
        nix-darwin.follows = "nix-darwin";
        # 26.05: its overlay builds casks from its own nixpkgs, and unstable
        # no longer evaluates on x86_64-darwin (L1)
        nixpkgs.follows = "nixpkgs-2605";
      };
    };
    brew-api = {
      url = "github:batteredbunny/brew-api";
      flake = false;
    };
    ## Trampolines for GUI .app bundles
    mac-app-util = {
      url = "github:mcflis/mac-app-util/fix/missing-icons";
      #url = "github:hraban/mac-app-util";
      inputs = {
        #nixpkgs.follows = "nixpkgs";
        flake-utils.follows = "flake-utils";
        systems.follows = "systems";
        cl-nix-lite.inputs.systems.follows = "systems";
      };
    };

    ## Keyboard
    kanata-tray = {
      url = "github:rszyma/kanata-tray";
      #url = "github:DivitMittal/kanata-tray/fix/nix-hostplatform-system";
      # No flake-utils input anymore.
      inputs.nixpkgs.follows = "nixpkgs";
    };
    TLTR = {
      url = "github:DivitMittal/TLTR";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        nixpkgs-x86_64-darwin.follows = "nixpkgs-2605";
        flake-parts.follows = "flake-parts";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };
    TLTR-userspace = {
      url = "github:DivitMittal/TLTR-userspace";
      # url = "path:/Users/div/Projects/Cfgs/TLTR-userspace";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        "nixpkgs-2605".follows = "nixpkgs-2605";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        import-tree.follows = "import-tree";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };

    ## Launcher (Raycast alternative)
    vicinae = {
      url = "github:vicinaehq/vicinae";
      # Don't follow nixpkgs: on darwin (where nixpkgs' vicinae is unsupported)
      # we use this flake's own package, and its pinned nixpkgs is what
      # vicinae.cachix.org has binaries for; nixpkgs' vicinae everywhere else.
      inputs.systems.follows = "systems";
    };
    audio-res-switcher = {
      url = "github:DivitMittal/AudioResSwitcher-Launcher";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        "nixpkgs-2605".follows = "nixpkgs-2605";
        import-tree.follows = "import-tree";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };

    ## Topology
    nix-topology = {
      url = "github:oddlama/nix-topology";
      inputs = {
        flake-parts.follows = "flake-parts";
        nixpkgs.follows = "nixpkgs";
      };
    };

    ## Misc.
    yazi = {
      url = "github:sxyazi/yazi";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-utils.follows = "flake-utils";
      };
    };
    yazi-plugins = {
      url = "github:yazi-rs/plugins";
      flake = false;
    };
    tgt = {
      ## Don't follow nixpkgs - tgt uses apple-sdk_12 which was removed in newer nixpkgs
      url = "github:FedericoBruzzone/tgt";
    };
    ## Notes tooling (zk, Obsidian) as home-manager modules
    PKMS = {
      url = "github:DivitMittal/PKMS";
      #url = "git+file:///Users/div/Projects/PKMS";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        "nixpkgs-2605".follows = "nixpkgs-2605";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        import-tree.follows = "import-tree";
        devshell.follows = "devshell";
        treefmt-nix.follows = "treefmt-nix";
        git-hooks.follows = "git-hooks";
        actions-nix.follows = "actions-nix";
      };
    };
  };

  ## These caches only contain binaries for packages used by this config,
  ## so they're scoped to the flake rather than polluting global nix settings.
  nixConfig = {
    extra-substituters = [
      "https://yazi.cachix.org"
      "https://wezterm.cachix.org"
      "https://cache.numtide.com"
      "https://vicinae.cachix.org"
      #"https://cache.lix.systems"
    ];
    extra-trusted-public-keys = [
      "yazi.cachix.org-1:Dcdz63NZKfvUCbDGngQDAZq6kOroIrFoyO064uvLh8k="
      "wezterm.cachix.org-1:kAbhjYUC9qvblTE+s7S+kl5XM1zVa4skO+E/1IDWdH0="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="
      #"cache.lix.systems:aBnZUw8zA7H35Cz2RyKFVs3H4PlGTLawyY5KRbvJR8o="
    ];
  };
}
