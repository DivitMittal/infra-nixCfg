{
  pkgs,
  hostPlatform,
  inputs,
  lib,
  ...
}: let
  onenote = pkgs.brewCasks.microsoft-onenote.overrideAttrs (oldAttrs: {
    installPhase =
      oldAttrs.installPhase
      + ''
        # Clean Resources
        echo "Removing entire Resources directory from microsoft-onenote installation..."
        local resource_dir="$out/Resources"

        if [ -d "$resource_dir" ]; then
          echo "Found directory '$resource_dir' and removing it..."
          rm -rf "$resource_dir"
        else
          echo "Warning: Resources directory '$resource_dir' not found. It may have been removed already or path is wrong." >&2
        fi
        echo "Finished cleanup (removed Resources) for microsoft-onenote."
      '';
  });
in {
  # Obsidian comes from the PKMS repo; the package choice stays here.
  imports = [inputs.PKMS.homeManagerModules.gui];

  home.packages = lib.attrsets.attrValues (
    {
      # Official Excalidraw CLI (render .excalidraw to PNG, Excalidraw+ workspace)
      excalidraw-cli = lib.custom.mkBunxBin "excalidraw" "@excalidraw/cli@latest";
    }
    # Darwin-only; home.packages rejects the null an if/else would leave elsewhere.
    // lib.optionalAttrs hostPlatform.isDarwin {
      inherit onenote;
      #notion =
      #  if hostPlatform.isDarwin
      #  then pkgs.brewCasks.notion.override {variation = "tahoe";}
      #  else null;
    }
  );

  programs.obsidian.package =
    if hostPlatform.isDarwin
    then pkgs.brewCasks.obsidian
    else pkgs.obsidian;
}
