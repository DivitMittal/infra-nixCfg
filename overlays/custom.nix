{inputs}: {
  # Custom overlay that provides additional packages from local directories
  #
  # Performance note: packagesFromDirectoryRecursive is efficient as it:
  # 1. Lazily evaluates packages (only builds what's actually used)
  # 2. Uses Nix's evaluation cache for directory structure scans
  # 3. Properly handles dependencies between packages
  #
  # The packages are organized by platform/type:
  # - customDarwin: macOS-specific packages
  # - custom: General custom packages for all platforms
  custom = self: super: let
    sources = super.callPackage ../pkgs/_sources/generated.nix {};
  in {
    customDarwin = super.lib.packagesFromDirectoryRecursive {
      callPackage = super.lib.customisation.callPackageWith (self // {inherit sources;});
      directory = ../pkgs/darwin;
    };
    custom = super.lib.packagesFromDirectoryRecursive {
      callPackage = super.lib.customisation.callPackageWith (self // {inherit sources;});
      directory = ../pkgs/custom;
    };
    # nixpkgs infat misses AppKit linkage — NSWorkspace is AppKit, not Foundation.
    # Upstream fix: add `env.NIX_LDFLAGS = "-framework AppKit"` to pkgs/by-name/in/infat/package.nix
    infat = super.infat.overrideAttrs (old: {
      env =
        (old.env or {})
        // super.lib.optionalAttrs super.stdenv.hostPlatform.isDarwin {
          NIX_LDFLAGS = toString [
            "-framework"
            "AppKit"
          ];
        };
    });
    # nixpkgs' vicinae is Linux-only (meta.platforms has no darwin).
    # aarch64-darwin: vicinae's own flake package (cached at vicinae.cachix.org).
    # x86_64-darwin: vicinae's pinned nixpkgs has dropped that system and throws,
    # and its numen input only exposes lib.systems.flakeExposed of that nixpkgs
    # (no x86_64-darwin either), so its overlay/packages can't be used. Build
    # both derivations directly against our 26.05-darwin pkgs, with the same
    # numen override vicinae's flake applies.
    # Linux: nixpkgs.
    #
    # All platforms: square off the UI. Only the launcher window's outer radius
    # is configurable (launcher_window.rounding); every inner radius (rows,
    # inputs, badges, popovers, pills) is a literal in the QML sources, so
    # zero the numeric and half-height (pill) ones. Spinners/arcs are left
    # alone since they use radiusX/radiusY.
    vicinae = let
      base =
        if super.stdenv.hostPlatform.system == "x86_64-darwin"
        then let
          numenSrc = inputs.vicinae.inputs.numen;
          numen = (self.callPackage "${numenSrc}/nix/package.nix" {src = numenSrc;}).override {withRepl = false;};
        in
          self.callPackage "${inputs.vicinae}/nix/vicinae.nix" {
            inherit numen;
            inherit (self) gcc15Stdenv;
          }
        else if super.stdenv.hostPlatform.isDarwin
        then inputs.vicinae.packages.${super.stdenv.hostPlatform.system}.default
        else super.vicinae;
    in
      base.overrideAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or []) ++ [self.gnused];
        postPatch =
          (old.postPatch or "")
          + ''
            find src -name '*.qml' -print0 | xargs -0 sed -i -E \
              -e 's/\b(radius|[A-Za-z]+Radius)(: *)[0-9.]+ *$/\1\20/' \
              -e 's/\b(radius|[A-Za-z]+Radius)(: *)([A-Za-z_.]+\.)?(height|width|_controlHeight) *\/ *2 *$/\1\20/'

            # macOS screenshots: Vicinae already falls back to scanning
            # `com.apple.screencapture location` (~/Pictures/Screenshots) when
            # Spotlight is off, but gates every file on the Spotlight xattr
            # `com.apple.metadata:kMDItemIsScreenCapture`. When a dedicated
            # screenshot folder (not ~/Desktop) is configured, accept any valid
            # image/video in it (readFiles already validates via QImageReader/MIME).
            if [ -f src/server/src/services/screenshots/macos/macos-screenshot-provider.mm ]; then
              substituteInPlace src/server/src/services/screenshots/macos/macos-screenshot-provider.mm \
                --replace-fail \
                  'if (hasCaptureAttribute(file.absoluteFilePath())) {' \
                  'if (directory != QStandardPaths::writableLocation(QStandardPaths::DesktopLocation) || hasCaptureAttribute(file.absoluteFilePath())) {'
            fi
          '';
      });
  };
}
