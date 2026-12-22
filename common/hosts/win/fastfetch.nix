## Fastfetch config on every Windows host, rendered from common/shared/fastfetch.nix.
## Windows can't resolve /nix/store paths, so deploy the sanitized Qezta ASCII
## logo into ~/.config/fastfetch/ and use type = "file-raw" (works across Windows
## Terminal, WezTerm, cmd, and SSH without image-protocol support, and preserves
## ANSI colors and literal `$` characters).
{
  self,
  config,
  lib,
  ...
}: let
  home = config.win.user.homeDirectory;
  qeztaLogo = import ./_qezta-logo.nix {inherit self lib;};
in {
  shared.fastfetch.logo = lib.mkDefault {
    type = "file-raw";
    source = "${home}\\.config\\fastfetch\\qezta-logo.txt";
  };

  win.files = {
    ".config/fastfetch/qezta-logo.txt".text = qeztaLogo.text;
    ".config/fastfetch/config.jsonc".text = builtins.toJSON config.shared.fastfetch.settings;
  };
}
