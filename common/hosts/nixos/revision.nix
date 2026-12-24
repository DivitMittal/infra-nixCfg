# Stamp every NixOS generation with the flake commit that built it, so
# `nixos-version --json` answers "which commit is this machine on?".
# Darwin already does this in common/hosts/darwin/misc.nix.
#
# Learned from nixarchy (modules/revision.nix): fall back to the dirty rev so
# a build from an uncommitted tree is still identifiable, and also expose a
# human-readable commit date via /etc/nixos-revision.
{
  self,
  lib,
  ...
}: let
  rev = self.rev or self.dirtyRev or null;
  shortRev = self.shortRev or self.dirtyShortRev or "unknown";
  d = self.lastModifiedDate or "";
  date =
    if d == ""
    then "unknown"
    else "${builtins.substring 0 4 d}-${builtins.substring 4 2 d}-${builtins.substring 6 2 d}";
in {
  system.configurationRevision = lib.mkDefault rev;
  environment.etc."nixos-revision".text = ''
    rev=${toString rev}
    shortRev=${shortRev}
    date=${date}
  '';
}
