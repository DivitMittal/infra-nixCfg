# Personal Rex server for Linux servers (T2, T3, VPS0-VPS2). See docs/rex.md.
#
# Official home-manager module from the pinned Rex preview flake. Listens only
# on the default per-user Unix socket (no ports); reach it over existing SSH.
# The NixOS side enables linger so the user service outlives SSH logins.
{
  config,
  inputs,
  ...
}: {
  imports = [inputs.rex.homeManagerModules.default];

  services.rex.enable = true;
  # The module runs the server but does not put `rex` on PATH.
  home.packages = [config.services.rex.package];
}
