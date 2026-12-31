{
  inputs,
  pkgs,
}: let
  inherit (pkgs) lib;
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  outPath = pkg: builtins.unsafeDiscardStringContext pkg.outPath;

  evalCliHome = defer:
    (inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      extraSpecialArgs = {
        inherit inputs;
        inherit (pkgs.stdenv) hostPlatform;
      };
      modules = [
        ../common/home/lazy-packages.nix
        {
          home = {
            username = "test";
            homeDirectory =
              if isDarwin
              then "/Users/test"
              else "/home/test";
            stateVersion = "25.05";
          };
          infra.lazyPackages.cli = defer;
          programs.deferredApps.cliPackages = lib.optional defer pkgs.ncdu;
        }
      ];
    }).config.home.packages;

  cliDeferred = evalCliHome true;
  ncdu = lib.findFirst (pkg: pkg.name == "deferred-ncdu") (throw "Missing ncdu wrapper") cliDeferred;
in
  if isDarwin
  then let
    inherit ((import ../lib/deferred-darwin-app.nix {inherit pkgs;})) mkDeferredDarwinApp mkDeferredDarwinBin;
    # Use a tiny existing derivation as the pinned target to verify zero closure retention.
    stub = mkDeferredDarwinApp {
      package = pkgs.hello;
      appName = "Demo App";
      binLinks.demo-cli = "bin/hello";
    };
    binStub = mkDeferredDarwinBin {
      package = pkgs.hello;
    };
  in
    assert !(builtins.elem pkgs.ncdu cliDeferred);
    assert !(builtins.elem pkgs.hello [stub binStub]);
    assert lib.getExe binStub == "${binStub}/bin/hello";
      pkgs.runCommandLocal "tests-deferred-apps" {} ''
        test -x ${ncdu}/bin/ncdu
        test ! -e ${ncdu}/share/applications
        head -n 1 ${ncdu}/bin/ncdu | grep -Eq '^#!/'
        grep -Fx 'OUT_PATH="${outPath pkgs.ncdu}"' ${ncdu}/bin/ncdu

        test -f "${stub}/Applications/Demo App.app/Contents/Info.plist"
        test -x "${stub}/Applications/Demo App.app/Contents/MacOS/deferred-demo-app"
        test -x "${stub}/bin/demo-cli"
        grep -Fq '${outPath pkgs.hello}' "${stub}/Applications/Demo App.app/Contents/MacOS/deferred-demo-app"
        grep -Fq '${outPath pkgs.hello}' "${stub}/bin/demo-cli"

        test -x "${binStub}/bin/hello"
        test ! -e "${binStub}/Applications"
        grep -Fq '${outPath pkgs.hello}' "${binStub}/bin/hello"
        ! grep -Fq 'display alert' "${binStub}/bin/hello"
        touch "$out"
      ''
  else let
    evalGuiHome = defer:
      (inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = {
          inherit inputs;
          inherit (pkgs.stdenv) hostPlatform;
        };
        modules = [
          ../common/home/lazy-packages.nix
          ../home/gui/3d-printing.nix
          {
            home = {
              username = "test";
              homeDirectory = "/home/test";
              stateVersion = "25.05";
            };
            infra.lazyPackages.blender = defer;
            programs.deferredApps.cliPackages = lib.optional defer pkgs.ncdu;
          }
        ];
      }).config.home.packages;
    eager = evalGuiHome false;
    deferred = evalGuiHome true;
    wrapper = name: lib.findFirst (pkg: pkg.name == "deferred-${name}") (throw "Missing ${name} wrapper") deferred;
    blender = wrapper "blender";
    linuxNcdu = wrapper "ncdu";
  in
    assert builtins.elem pkgs.blender eager;
    assert !(builtins.elem pkgs.blender deferred);
    assert !(builtins.elem pkgs.ncdu deferred);
      pkgs.runCommandLocal "tests-deferred-apps" {} ''
        test -x ${blender}/bin/blender
        test -f ${blender}/share/applications/blender.desktop
        grep -Fx 'Categories=Graphics;3DGraphics' ${blender}/share/applications/blender.desktop
        test -x ${linuxNcdu}/bin/ncdu
        test ! -e ${linuxNcdu}/share/applications
        head -n 1 ${blender}/bin/blender | grep -Eq '^#!/'
        head -n 1 ${linuxNcdu}/bin/ncdu | grep -Eq '^#!/'
        grep -Fx 'OUT_PATH="${outPath pkgs.blender}"' ${blender}/bin/blender
        grep -Fx 'OUT_PATH="${outPath pkgs.ncdu}"' ${linuxNcdu}/bin/ncdu
        touch "$out"
      ''
