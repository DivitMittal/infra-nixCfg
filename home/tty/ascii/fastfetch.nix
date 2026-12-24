{
  self,
  pkgs,
  config,
  lib,
  ...
}: let
  inherit (lib) mkIf mkAfter;
in {
  programs.fish.loginShellInit = mkIf (config.programs.fastfetch.enable && config.programs.fish.enable) (mkAfter ''
    test "$TERM_PROGRAM" = "WezTerm"; and fastfetch
  '');

  shared.fastfetch.logo = {
    type = "iterm";
    source = self + "/assets/qezta.png";
    height = 20;
    width = 40;
    preserveAspectRatio = true; #iterm only
  };

  programs.fastfetch = {
    enable = true;
    package = pkgs.fastfetch;

    # Shared with the Windows hosts via nix-win (see common/shared/fastfetch.nix).
    settings = config.shared.fastfetch.settings;
  };
}
