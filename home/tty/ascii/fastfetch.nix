{
  self,
  pkgs,
  config,
  ...
}: {
  # The login greeting is areofyl/fetch (./fetch.nix), which shows these same info
  # lines beside an animated ASCII logo. This one keeps the image.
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
