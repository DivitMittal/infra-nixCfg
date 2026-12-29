# userborn rewrites /etc/passwd, group and shadow on activation even when no
# users are declared: it edits root's entry and adds NixOS's groups. Accounts
# stay with the host's own distribution, so a host that declares users.users has
# to turn this back on. Until then each activation logs a harmless "Unit
# userborn.service not found". (900 beats upstream's mkDefault.)
{lib, ...}: {
  services.userborn.enable = lib.mkOverride 900 false;
}
