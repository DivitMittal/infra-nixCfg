{
  hostPlatform,
  # inputs,
  lib,
  ...
}: {
  # Disabled: Obsidian is no longer used (PKMS.homeManagerModules.gui only configures Obsidian).
  # imports = [inputs.PKMS.homeManagerModules.gui];

  home.packages = lib.attrsets.attrValues (
    {
      # Official Excalidraw CLI (render .excalidraw to PNG, Excalidraw+ workspace)
      excalidraw-cli = lib.custom.mkBunxBin "excalidraw" "@excalidraw/cli@latest";
    }
    # Darwin-only; home.packages rejects the null an if/else would leave elsewhere.
    // lib.optionalAttrs hostPlatform.isDarwin {
      # inherit onenote;
      #notion =
      #  if hostPlatform.isDarwin
      #  then pkgs.brewCasks.notion.override {variation = "tahoe";}
      #  else null;
    }
  );

  # programs.obsidian.package =
  #   if hostPlatform.isDarwin
  #   then pkgs.brewCasks.obsidian
  #   else pkgs.obsidian;
}
