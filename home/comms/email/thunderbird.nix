{
  pkgs,
  inputs,
  ...
}: let
  tb = pkgs.nur.repos.rycee.thunderbird-addons;
  ## Disabled for Thunderbird 162.0 incompatibility (strict_max_version: "148.*").
  ## Re-enable once upstream supports TB 162.x.
  # buildXpi = pkgs.nur.repos.rycee.lib.mozilla.mkBuildMozillaXpiAddon {inherit (pkgs) stdenv fetchurl;};
  # markdown-here-revival = buildXpi {
  #   pname = "markdown-here-revival";
  #   version = "4.0.9.1";
  #   addonId = "markdown-here-revival@xul.calypsoblue.org";
  #   url = "https://addons.thunderbird.net/thunderbird/downloads/file/1044024/markdown_here_revival-4.0.9.1-tb.xpi?src=";
  #   sha256 = "17iy2c81pccbzcz572f84w7rz54zqh8ikn8gj662h9n370kakyv6";
  #   meta = {};
  # };
in {
  imports = [
    inputs.infra-nixCfg-secrets.homeManagerConfigurations.tbAccounts
  ];

  programs.thunderbird = {
    enable = true;
    package = pkgs.thunderbird;

    profiles."main" = {
      isDefault = true;

      settings = {
        "extensions.autoDisableScopes" = 0;
      };

      extensions = [
        tb.send-later # 10.8.2 (compatible through TB 164.*)
        ## Disabled for Thunderbird 162.0 incompatibility (128.5.13 strict_max_version: "161.*").
        ## Re-enable once NUR ships a version supporting TB 162.x.
        # tb.provider-for-google-calendar
        ## Disabled for Thunderbird 162.0 incompatibility (4.0.9.1 strict_max_version: "148.*").
        # markdown-here-revival
      ];
    };
  };
}
