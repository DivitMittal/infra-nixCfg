{
  pkgs,
  hostPlatform,
  ...
}: {
  home.packages = builtins.attrValues {
    onlyoffice =
      if hostPlatform.isDarwin
      then pkgs.brewCasks.onlyoffice
      else pkgs.onlyoffice;
  };
}
