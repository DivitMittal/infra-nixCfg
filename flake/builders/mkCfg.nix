{
  inputs,
  lib,
  withSystem,
  self,
  ...
}: let
  mkCfg = {
    hostName,
    class,
    system,
    additionalModules ? [],
    extraSpecialArgs ? {},
    # Per-host override of the nix-on-droid flake used to build a `droid`-class
    # host, e.g. Termux Launcher's fork (inputs.nix-on-droid-launcher) for a
    # host running the launcher's Nix edition instead of stock nix-on-droid.
    nixOnDroidSource ? inputs.nix-on-droid,
  }:
    withSystem system (ctx: let
      configGenerator = rec {
        nixos = lib.nixosSystem;
        darwin = inputs.nix-darwin.lib.darwinSystem;
        droid = nixOnDroidSource.lib.nixOnDroidConfiguration;
        home = inputs.home-manager.lib.homeManagerConfiguration;
        iso = nixos;
        netboot = nixos;
        # Takes neither pkgs nor lib, so both go in through the module system;
        # otherwise it would import a second nixpkgs without this flake's config
        # and overlays.
        system-manager = {
          pkgs,
          lib,
          modules,
          specialArgs,
        }:
          inputs.system-manager.lib.makeSystemConfig {
            specialArgs = specialArgs // {inherit lib;};
            modules =
              modules
              ++ [
                {
                  nixpkgs.hostPlatform = system;
                  _module.args.pkgs = lib.mkForce pkgs;
                }
              ];
          };
      };
      inherit (ctx.pkgs.stdenvNoCC) hostPlatform;
      inherit (lib.attrsets) optionalAttrs mergeAttrsList;
      pkgs = ctx.pkgs.extend (
        self: super:
          mergeAttrsList [
            {
              master = inputs.nixpkgs-master.legacyPackages.${hostPlatform.system};
              stable = inputs."nixpkgs-2605".legacyPackages.${hostPlatform.system};
              # `stable` above shadows the `stable ? true` bool argument of
              # kicad's callPackage, which breaks kicad and everything that
              # depends on it (e.g. atopile via kicadcliwrapper). Pin it back.
              kicad = super.kicad.override {stable = true;};
              kicad-small = super.kicad-small.override {stable = true;};
            }
            # (optionalAttrs hostPlatform.isDarwin {
            #   darwinStable = inputs.nixpkgs-darwin.legacyPackages.${hostPlatform.system};
            # })
            (
              optionalAttrs (class == "home") (mergeAttrsList [
                (inputs.nur.overlays.default self super)
                (optionalAttrs hostPlatform.isDarwin (inputs.brew-nix.overlays.default self super))
              ])
            )
            (optionalAttrs (class == "droid") (let
              # Under proot on Android, GNU coreutils >= 9.11 `cp -pr` fails in
              # unpackPhase on read-only store directory sources ("setting
              # permissions for 'source': No such file or directory"). Putting
              # uutils-coreutils-noprefix ahead of GNU coreutils in PATH for the
              # uncached nix-on-droid-launcher derivations lets M1 build on-device
              # without rebuilding stdenv.
              prootUnpackFix = drv:
                if (drv ? overrideAttrs) && builtins.elem (drv.name or "") ["termux-am" "termux-tools"]
                then
                  drv.overrideAttrs (old: {
                    nativeBuildInputs = [super.uutils-coreutils-noprefix] ++ (old.nativeBuildInputs or []);
                  })
                else drv;
            in
              (nixOnDroidSource.overlays.default self super)
              // {
                callPackage = fn: args: prootUnpackFix (super.callPackage fn args);
              }))
          ]
      );
      # Re-extend lib with pkgs now available, partially applying it into the helpers
      # so call sites don't need to pass pkgs explicitly.
      lib' = lib.extend (_: prev:
        {
          custom =
            prev.custom
            // {
              mkZbxBin = prev.custom.mkZbxBin pkgs;
              mkUvxBin = prev.custom.mkUvxBin pkgs;
              mkBunxBin = prev.custom.mkBunxBin pkgs;
            };
        }
        # Intel Macs: unstable lib dropped x86_64-darwin from platforms.darwin,
        # which makes HM's assertPlatform reject darwin-only modules there.
        // optionalAttrs (hostPlatform.system == "x86_64-darwin") {
          inherit (inputs."nixpkgs-2605".lib) platforms;
        });
      palette = import (self + "/lib/palette.nix") {inherit pkgs;};
      specialArgs =
        {
          inherit self inputs hostPlatform;
          inherit (palette) base16Scheme;
        }
        // extraSpecialArgs;
      modules = let
        commonDir = self + "/common";
        inherit (lib.lists) optionals;
      in
        [
          {hostSpec = {inherit hostName;};}
          (inputs.import-tree (commonDir + "/shared"))
        ]
        ++ optionals (class != "droid") [(inputs.import-tree (commonDir + "/all"))]
        ++ optionals (class == "droid") [(commonDir + "/all/hostSpec.nix")]
        # hosts/all sets NixOS and nix-darwin options (hostname, fonts, shells)
        # that system-manager leaves to the host's own distribution.
        ++ optionals (!(builtins.elem class ["home" "droid" "system-manager"])) [(inputs.import-tree (commonDir + "/hosts/all"))]
        ++ optionals (class == "home") [
          (inputs.import-tree (commonDir + "/home"))
          self.outputs.homeManagerModules.default
        ]
        ++ optionals (class != "home") [
          (inputs.import-tree (commonDir + "/hosts/${class}"))
          (inputs.import-tree (self + "/hosts/${class}/${hostName}"))
        ]
        ++ optionals (class == "iso") [(inputs.import-tree (commonDir + "/hosts/nixos"))]
        ++ optionals (class == "nixos" || class == "iso") [
          inputs.nix-topology.nixosModules.default
        ]
        ++ optionals (class == "nixos") [
          inputs.disko.nixosModules.disko
        ]
        ++ optionals (class == "darwin") [self.outputs.darwinModules.default]
        # The bundled uninstaller re-evaluates nix-darwin with its own release
        # check, which x86_64-darwin's nixpkgs-2605 pin can't pass.
        ++ optionals (class == "darwin" && hostPlatform.system == "x86_64-darwin") [
          {system.tools.darwin-uninstaller.enable = lib.mkForce false;}
        ]
        ++ additionalModules;
    in
      # hostSystem lets tooling (flake/actions/eval.nix) pick a runner without
      # evaluating the configuration's modules.
      configGenerator.${class} (mergeAttrsList [
        {inherit pkgs modules;}
        (optionalAttrs (class != "droid" && class != "home") {inherit specialArgs;})
        (optionalAttrs (class != "droid") {lib = lib';})
        # x86_64-darwin pkgs come from nixpkgs-2605 while nix-darwin tracks
        # master (26.11); the mismatch is deliberate, so skip the release check.
        (optionalAttrs (class == "darwin" && hostPlatform.system == "x86_64-darwin") {
          enableNixpkgsReleaseCheck = false;
        })
        (
          optionalAttrs (class == "home") {
            extraSpecialArgs = specialArgs;
          }
        )
        (
          optionalAttrs (class == "droid") {
            extraSpecialArgs = specialArgs // {lib = lib';};
          }
        )
      ])
      // {hostSystem = system;});
in {
  _module.args = {
    inherit mkCfg;
  };
}
