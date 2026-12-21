{
  lib,
  inputs,
  hostPlatform,
  ...
}: {
  imports =
    [(inputs.import-tree ./ide)]
    ++ [(inputs.import-tree ./music)]
    ++ [(inputs.import-tree ./vicinae)]
    ++ [
      ./3d-printing.nix
      ./comms.nix
      ./docs.nix
      ./electronics.nix
      ./lan.nix
      ./notes.nix
      ./office.nix
      ./quant.nix
      ./video.nix
      ./vpn.nix
    ]
    ++ lib.lists.optionals hostPlatform.isDarwin [(inputs.import-tree ./darwin)]
    ++ lib.lists.optionals hostPlatform.isLinux [
      (inputs.import-tree ./linux)
      inputs.deferred-apps.homeManagerModules.default
    ]
    ++ [
      inputs.term-nixCfg.homeManagerConfigurations.gui
    ];
}
