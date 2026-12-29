{
  config,
  pkgs,
  ...
}: let
  # adbfs-rootless left nixpkgs with fuse2. M1 already runs sshd under
  # nix-on-droid (`Host M1` in ~/.ssh/config, port 8022), so mount its home
  # over sshfs (fuse3) instead.
  droid-m1 = pkgs.writeShellScriptBin "Droid-M1" ''
    mountpoint="$HOME/mnt/Droid-M1"
    mkdir -p "$mountpoint"
    exec ${pkgs.sshfs}/bin/sshfs M1: "$mountpoint" -f -o reconnect,ServerAliveInterval=15
  '';
in {
  home.sessionVariables.ANDROID_USER_HOME = "${config.xdg.dataHome}/android";

  home.packages = [
    pkgs.android-tools
    pkgs.scrcpy
    droid-m1
  ];
}
