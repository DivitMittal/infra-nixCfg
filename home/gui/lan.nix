{
  lib,
  hostPlatform,
  pkgs,
  ...
}: {
  home.packages =
    [pkgs.stc-cli] # Syncthing status in the terminal
    ++ lib.optionals hostPlatform.isLinux [pkgs.syncthing];

  # Replaced by croc (home/tty/network/misc.nix).
  # localsend =
  #   if hostPlatform.isDarwin
  #   then pkgs.brewCasks.localsend
  #   else pkgs.localsend;

  # ~/Sync carries passkeys.kdbx to the other devices, so Syncthing runs headless
  # from login on macOS. Devices and folders are managed in the web UI
  # (http://127.0.0.1:8384) and kept in ~/Library/Application Support/Syncthing.
  services.syncthing.enable = hostPlatform.isDarwin;
}
