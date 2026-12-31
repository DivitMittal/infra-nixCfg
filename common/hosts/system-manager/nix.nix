# common/all/conf.nix enables `nix`, so activation replaces the installer's
# /etc/nix/nix.conf with this fleet's caches and trusted users. The original is
# backed up and comes back on deactivation; the installer keeps the daemon.
_: {
  nix.settings = {
    # No binfmt or Rosetta here to back the fleet-wide foreign platforms.
    extra-platforms = [];
  };

  # As in common/hosts/all/conf.nix; also keeps nixpkgs' source out of the closure.
  nixpkgs.flake = {
    setFlakeRegistry = false;
    setNixPath = false;
  };
}
