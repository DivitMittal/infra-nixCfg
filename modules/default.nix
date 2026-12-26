{
  self,
  inputs,
  ...
}: {
  flake.homeManagerModules = {
    all = inputs.import-tree (self + "/modules/home");
    default = self.outputs.homeManagerModules.all;

    # Individual modules for selective importing
    discordo = import ./home/discordo.nix;
    glow = import ./home/glow.nix;
    ov = import ./home/ov.nix;
    qezta-wall = import ./home/qezta-wall.nix;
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
    egress = import ./hosts/darwin/egress.nix;
    kanata = import ./hosts/darwin/kanata.nix;
    kanata-tray = import ./hosts/darwin/kanata-tray.nix;
    spotifyd = import ./hosts/darwin/spotifyd.nix;
  };
}
