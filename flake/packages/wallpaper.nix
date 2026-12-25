_: {
  # `nix build .#qezta-wall` and `.#qezta-spin` build just the live wallpaper,
  # without evaluating a home profile.
  perSystem = {pkgs, ...}: {
    packages = {inherit (pkgs.custom) qezta-wall qezta-spin;};
  };
}
