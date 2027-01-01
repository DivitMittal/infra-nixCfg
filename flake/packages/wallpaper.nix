_: {
  # `nix build .#qezta-wall`, `.#qezta-ascii` and `.#qezta-spin` build just the
  # live wallpaper, without evaluating a home profile.
  perSystem = {pkgs, ...}: {
    packages = {inherit (pkgs.custom) qezta-wall qezta-ascii qezta-spin;};
  };
}
