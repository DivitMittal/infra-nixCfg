_: {
  # `nix build .#qezta-wall`, `.#qezta-ascii` and `.#qezta-spin` build just the
  # live wallpaper, and `.#areofyl-fetch` the greeting that plays the same logo,
  # without evaluating a home profile.
  perSystem = {pkgs, ...}: {
    packages = {
      inherit (pkgs) areofyl-fetch;
      inherit (pkgs.custom) qezta-wall qezta-ascii qezta-spin;
    };
  };
}
