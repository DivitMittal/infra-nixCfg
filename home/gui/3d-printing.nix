{
  config,
  pkgs,
  hostPlatform,
  lib,
  ...
}: let
  deferBlender = hostPlatform.isLinux && config.infra.lazyPackages.blender;
  blender =
    if hostPlatform.isDarwin
    then pkgs.brewCasks.blender
    else pkgs.blender;
in {
  options.infra.lazyPackages.blender = lib.mkEnableOption "on-demand Blender on Linux";

  config =
    {
      assertions = [
        {
          assertion = !config.infra.lazyPackages.blender || hostPlatform.isLinux;
          message = "infra.lazyPackages.blender is only supported on Linux.";
        }
      ];

      home.packages =
        lib.attrValues {
          ## Parametric CAD
          freecad =
            if hostPlatform.isDarwin
            then pkgs.brewCasks.freecad
            else pkgs.freecad;

          ## Python CAD (build123d), not packaged in nixpkgs. Runs Python in an
          ## ephemeral uv env with build123d + ocp_vscode, so `show()` works with
          ## OCP CAD Viewer (`python -m ocp_vscode` for the standalone viewer)
          build123d = pkgs.writeShellScriptBin "build123d" ''
            exec ${pkgs.uv}/bin/uv run --no-project --with build123d --with ocp_vscode python "$@"
          '';
        }
        ++ lib.optional (!deferBlender) blender;
    }
    // lib.optionalAttrs hostPlatform.isLinux {
      programs.deferredApps = lib.mkIf deferBlender {
        enable = true;
        extraApps.blender = {
          package = blender;
          categories = ["Graphics" "3DGraphics"];
        };
      };
    };
}
