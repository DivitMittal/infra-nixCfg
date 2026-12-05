{pkgs, ...}: {
  # Android's uid for com.termux.launcher.nix on this phone (OnePlus 15R), read
  # with `adb shell pm list packages -U | grep termux.launcher.nix`.
  # Pinned because deploys build off-device, where `id -u` is the builder's.
  # Changes if the app is reinstalled.
  user = {
    uid = 10062;
    gid = 10062;
    shell = "${pkgs.fish}/bin/fish";
  };

  # Edit, then `nix-on-droid switch --flake .#M1`.
  launcher.toolkits = {
    shell = true;
    eyeCandy = true;
    editor = true;
    build = true;
    gui = true;
  };
}
