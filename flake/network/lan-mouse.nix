{lib, ...}: let
  desk = (lib.evalModules {modules = [../../common/shared/lan-mouse.nix];}).config.shared.lanMouse;
in {
  # Exposed for inspection; L2's Windows boot applies its part through nix-win
  # (hosts/win/L2/lan-mouse.nix).
  flake.lanMouse = {
    inherit (desk) peers layout configurations windows;
  };
}
