{
  self,
  inputs,
  ...
}: {
  flake.androidModules = {
    all = {imports = [./hosts/android/enforcedoze.nix ./hosts/android/extensions.nix ./hosts/android/kernelsu.nix ./hosts/android/keyboard.nix ./hosts/android/koreader.nix ./hosts/android/managed-config.nix ./hosts/android/rexpocket.nix ./hosts/android/sounds.nix ./hosts/android/syncthing.nix ./hosts/android/thunderbird.nix ./hosts/android/titanium.nix ./hosts/android/vector.nix];};
    default = self.outputs.androidModules.all;
    enforcedoze = import ./hosts/android/enforcedoze.nix;
    extensions = import ./hosts/android/extensions.nix;
    kernelsu = import ./hosts/android/kernelsu.nix;
    keyboard = import ./hosts/android/keyboard.nix;
    koreader = import ./hosts/android/koreader.nix;
    managed-config = import ./hosts/android/managed-config.nix;
    rexpocket = import ./hosts/android/rexpocket.nix;
    sounds = import ./hosts/android/sounds.nix;
    titanium = import ./hosts/android/titanium.nix;
    syncthing = import ./hosts/android/syncthing.nix;
    thunderbird = import ./hosts/android/thunderbird.nix;
    vector = import ./hosts/android/vector.nix;
  };

  flake.homeManagerModules = {
    all = inputs.import-tree (self + "/modules/home");
    default = self.outputs.homeManagerModules.all;

    # Individual modules for selective importing
    discordo = import ./home/discordo.nix;
    glow = import ./home/glow.nix;
    ov = import ./home/ov.nix;
    soloist = import ./home/soloist.nix;
    spotatui = import ./home/spotatui.nix;
    spotifyd = import ./home/spotifyd.nix;
    warpd = import ./home/warpd.nix;
    wiki-tui = import ./home/wiki-tui.nix;
  };

  flake.darwinModules = {
    all = inputs.import-tree (self + "/modules/hosts/darwin");
    default = self.outputs.darwinModules.all;

    # Individual modules for selective importing
    daemon-buster = import ./hosts/darwin/daemon-buster.nix;
    kanata = import ./hosts/darwin/kanata.nix;
    kanata-tray = import ./hosts/darwin/kanata-tray.nix;
    spotifyd = import ./hosts/darwin/spotifyd.nix;
  };
}
