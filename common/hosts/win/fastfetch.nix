## Fastfetch config on every Windows host, rendered from common/shared/fastfetch.nix.
## Windows can't resolve /nix/store paths, so default to the builtin Windows logo.
{
  config,
  lib,
  ...
}: {
  shared.fastfetch.logo = lib.mkDefault {
    type = "builtin";
    source = "windows";
  };

  win.files.".config/fastfetch/config.jsonc".text = builtins.toJSON config.shared.fastfetch.settings;
}
