{
  config,
  pkgs,
  ...
}: let
  home = config.user.home;
  boot = pkgs.writeText "syncthing-boot" (builtins.replaceStrings ["@syncthing@"] ["${pkgs.syncthing}/bin/syncthing"] (builtins.readFile ./syncthing-boot.sh));
in {
  environment.packages = [pkgs.syncthing];
  build.activation.syncthing-setup = ''
    $DRY_RUN_CMD mkdir -p "${home}/.termux/boot"
    $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -m 700 ${boot} "${home}/.termux/boot/syncthing"
  '';
}
