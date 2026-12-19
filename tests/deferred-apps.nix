{
  inputs,
  pkgs,
}: let
  inherit (pkgs) lib;
  evalHome = defer:
    (inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      extraSpecialArgs = {inherit (pkgs.stdenv) hostPlatform;};
      modules = [
        inputs.deferred-apps.homeManagerModules.default
        ../home/gui/3d-printing.nix
        {
          home = {
            username = "test";
            homeDirectory = "/home/test";
            stateVersion = "25.05";
          };
          infra.lazyPackages.blender = defer;
          programs.deferredApps = {
            iconTheme.enable = false;
            cliPackages = lib.optional defer pkgs.ncdu;
          };
        }
      ];
    }).config.home.packages;
  eager = evalHome false;
  deferred = evalHome true;
  wrapper = name: lib.findFirst (pkg: pkg.name == "deferred-${name}") (throw "Missing ${name} wrapper") deferred;
  blender = wrapper "blender";
  ncdu = wrapper "ncdu";
  outPath = pkg: builtins.unsafeDiscardStringContext pkg.outPath;
in
  assert builtins.elem pkgs.blender eager;
  assert !(builtins.elem pkgs.blender deferred);
  assert !(builtins.elem pkgs.ncdu deferred);
    pkgs.runCommandLocal "tests-deferred-apps" {} ''
      test -x ${blender}/bin/blender
      test -f ${blender}/share/applications/blender.desktop
      grep -Fx 'Categories=Graphics;3DGraphics' ${blender}/share/applications/blender.desktop
      test -x ${ncdu}/bin/ncdu
      test ! -e ${ncdu}/share/applications
      grep -Fx 'OUT_PATH="${outPath pkgs.blender}"' ${blender}/bin/blender
      grep -Fx 'OUT_PATH="${outPath pkgs.ncdu}"' ${ncdu}/bin/ncdu
      touch "$out"
    ''
