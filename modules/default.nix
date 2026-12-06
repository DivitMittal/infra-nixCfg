{
  self,
  inputs,
  ...
}: {
  flake.androidModules = {
    all = {imports = [./android/extensions.nix ./android/keyboard.nix ./android/koreader.nix ./android/thunderbird.nix];};
    default = self.outputs.androidModules.all;
    extensions = import ./android/extensions.nix;
    keyboard = import ./android/keyboard.nix;
    koreader = import ./android/koreader.nix;
    thunderbird = import ./android/thunderbird.nix;
  };

  flake.homeManagerModules = {
    all = inputs.import-tree (self + "/modules/home");
    default = self.outputs.homeManagerModules.all;

    # Individual modules for selective importing
    discordo = import ./home/discordo.nix;
    glow = import ./home/glow.nix;
    ov = import ./home/ov.nix;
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
