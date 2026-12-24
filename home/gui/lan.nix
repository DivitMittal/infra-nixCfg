{
  lib,
  hostPlatform,
  pkgs,
  ...
}: let
  syncthing =
    if hostPlatform.isDarwin
    then pkgs.brewCasks.syncthing-app
    else pkgs.syncthing;
in {
  home.packages = lib.attrsets.attrValues {
    inherit syncthing;

    # Replaced by croc (home/tty/network/misc.nix).
    # localsend =
    #   if hostPlatform.isDarwin
    #   then pkgs.brewCasks.localsend
    #   else pkgs.localsend;
  };

  # ~/Sync carries passkeys.kdbx to the other devices, so start Syncthing at
  # login. It opens once per login: quitting it from the menu bar still works.
  launchd.agents.syncthing-app = lib.mkIf hostPlatform.isDarwin {
    enable = true;
    config = {
      ProgramArguments = ["/usr/bin/open" "-g" "${syncthing}/Applications/Syncthing.app"];
      RunAtLoad = true;
    };
  };
}
