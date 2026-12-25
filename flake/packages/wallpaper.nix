_: {
  # `nix build .#asciiwall` and `.#qezta-spin` build just the live wallpaper,
  # without evaluating a home profile.
  perSystem = {pkgs, ...}: {
    packages = {inherit (pkgs.custom) asciiwall qezta-spin;};
  };
}
