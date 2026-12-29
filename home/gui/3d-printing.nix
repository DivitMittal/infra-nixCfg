{
  config,
  pkgs,
  hostPlatform,
  lib,
  ...
}: let
  deferBlender = config.infra.lazyPackages.blender;
  deferFreecad = config.infra.lazyPackages.cad;

  freecad =
    if hostPlatform.isDarwin
    then pkgs.brewCasks.freecad
    else pkgs.freecad;

  blender =
    if hostPlatform.isDarwin
    then pkgs.brewCasks.blender
    else pkgs.blender;

  mkApp = defer: pkg: appName:
    if !defer
    then [pkg]
    else if hostPlatform.isDarwin
    then [
      (lib.custom.mkDeferredDarwinApp pkgs {
        package = pkg;
        inherit appName;
      })
    ]
    else [];
in {
  home.packages =
    [
      ## Python CAD (build123d), not packaged in nixpkgs. Runs Python in an
      ## ephemeral uv env with build123d + ocp_vscode, so `show()` works with
      ## OCP CAD Viewer (`python -m ocp_vscode` for the standalone viewer)
      (pkgs.writeShellScriptBin "build123d" ''
        exec ${pkgs.uv}/bin/uv run --no-project --with build123d --with ocp_vscode python "$@"
      '')
    ]
    ++ mkApp deferFreecad freecad "FreeCAD"
    ++ mkApp deferBlender blender "Blender";

  programs.deferredApps.extraApps = lib.mkIf hostPlatform.isLinux (
    lib.optionalAttrs deferBlender {
      blender = {
        package = blender;
        categories = ["Graphics" "3DGraphics"];
      };
    }
    // lib.optionalAttrs deferFreecad {
      freecad = {
        package = freecad;
        categories = ["Graphics" "Engineering"];
      };
    }
  );
}
