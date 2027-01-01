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
    mkPrebuiltBin = {
      pname,
      source,
      bins ? [pname],
      mainProgram ? builtins.head bins,
      isZip ? false,
      stripPrefix ? "v",
      extraInstall ? "",
    }:
      self.stdenvNoCC.mkDerivation {
        inherit pname;
        version = self.lib.removePrefix stripPrefix source.version;
        inherit (source) src;
        sourceRoot = ".";
        nativeBuildInputs = self.lib.optional isZip self.unzip;
        dontConfigure = true;
        dontBuild = true;
        # Preserve upstream macOS code signatures.
        dontFixup = true;
        installPhase = ''
          runHook preInstall
          mkdir -p "$out/bin"
          for bin in ${self.lib.escapeShellArgs bins}; do
            found=$(find . -maxdepth 4 -type f -perm -u+x -name "$bin" \
              ! -path '*/man/*' ! -path '*/completions/*' ! -path '*/complete/*' \
              | LC_ALL=C sort | head -n 1)
            if [ -z "$found" ]; then
              found=$(find . -maxdepth 4 -type f -name "$bin" \
                ! -path '*/man/*' ! -path '*/completions/*' ! -path '*/complete/*' \
                | LC_ALL=C sort | head -n 1)
            fi
            if [ -z "$found" ]; then
              echo "mkPrebuiltBin: binary '$bin' not found in archive for ${pname}" >&2
              find . -maxdepth 4 >&2
              exit 1
            fi
            install -Dm755 "$found" "$out/bin/$bin"
          done
          ${extraInstall}
          runHook postInstall
        '';
        meta =
          (super.${pname}.meta or {})
          // {
            inherit mainProgram;
            outputsToInstall = ["out"];
            platforms = ["x86_64-darwin"];
            sourceProvenance = with self.lib.sourceTypes; [binaryNativeCode];
          };
      };
    intelDarwinBins = {
      atuin = mkPrebuiltBin {
        pname = "atuin";
        source = sources.atuin-x86_64-darwin;
      };
      rtk = mkPrebuiltBin {
        pname = "rtk";
        source = sources.rtk-x86_64-darwin;
      };
      ripgrep = mkPrebuiltBin {
        pname = "ripgrep";
        source = sources.ripgrep-x86_64-darwin;
        bins = ["rg"];
        stripPrefix = "";
      };
      uv = mkPrebuiltBin {
        pname = "uv";
        source = sources.uv-x86_64-darwin;
        bins = ["uv" "uvx"];
        mainProgram = "uv";
        stripPrefix = "";
      };
      bun = mkPrebuiltBin {
        pname = "bun";
        source = sources.bun-x86_64-darwin;
        isZip = true;
        stripPrefix = "bun-v";
        extraInstall = ''
          ln -s bun "$out/bin/bunx"
        '';
      };
      jujutsu = mkPrebuiltBin {
        pname = "jujutsu";
        source = sources.jujutsu-x86_64-darwin;
        bins = ["jj"];
      };
      dolt = mkPrebuiltBin {
        pname = "dolt";
        source = sources.dolt-x86_64-darwin;
      };
      glow = mkPrebuiltBin {
        pname = "glow";
        source = sources.glow-x86_64-darwin;
        stripPrefix = "";
      };
      k9s = mkPrebuiltBin {
        pname = "k9s";
        source = sources.k9s-x86_64-darwin;
      };
      beads = mkPrebuiltBin {
        pname = "beads";
        source = sources.beads-x86_64-darwin;
        bins = ["bd"];
        stripPrefix = "";
      };
      fabric-ai = mkPrebuiltBin {
        pname = "fabric-ai";
        source = sources.fabric-ai-x86_64-darwin;
        bins = ["fabric"];
      };
      doggo = mkPrebuiltBin {
        pname = "doggo";
        source = sources.doggo-x86_64-darwin;
      };
      ovhcloud-cli = mkPrebuiltBin {
        pname = "ovhcloud-cli";
        source = sources.ovhcloud-cli-x86_64-darwin;
        bins = ["ovhcloud"];
      };
      starship = mkPrebuiltBin {
        pname = "starship";
        source = sources.starship-x86_64-darwin;
      };
      fzf = mkPrebuiltBin {
        pname = "fzf";
        source = sources.fzf-x86_64-darwin;
        stripPrefix = "";
      };
      zoxide = mkPrebuiltBin {
        pname = "zoxide";
        source = sources.zoxide-x86_64-darwin;
        stripPrefix = "";
      };
      yazi = mkPrebuiltBin {
        pname = "yazi";
        source = sources.yazi-x86_64-darwin;
        bins = ["yazi" "ya"];
        isZip = true;
        extraInstall = ''
          install -Dm644 yazi-*/completions/yazi.fish "$out/share/fish/vendor_completions.d/yazi.fish"
          install -Dm644 yazi-*/completions/ya.fish "$out/share/fish/vendor_completions.d/ya.fish"
          install -Dm644 yazi-*/completions/_yazi "$out/share/zsh/site-functions/_yazi"
          install -Dm644 yazi-*/completions/_ya "$out/share/zsh/site-functions/_ya"
          install -Dm644 yazi-*/completions/yazi.bash "$out/share/bash-completion/completions/yazi"
          install -Dm644 yazi-*/completions/ya.bash "$out/share/bash-completion/completions/ya"
        '';
      };
      carapace = mkPrebuiltBin {
        pname = "carapace";
        source = sources.carapace-x86_64-darwin;
        stripPrefix = "";
      };
      lazyworktree = mkPrebuiltBin {
        pname = "lazyworktree";
        source = sources.lazyworktree-x86_64-darwin;
      };
      ov = mkPrebuiltBin {
        pname = "ov";
        source = sources.ov-x86_64-darwin;
        isZip = true;
        stripPrefix = "";
      };
      cyme = mkPrebuiltBin {
        pname = "cyme";
        source = sources.cyme-x86_64-darwin;
      };
      # Keep scrcpy-server alongside the real scrcpy binary in libexec and omit
      # the bundled adb so it does not collide with android-tools in PATH.
      scrcpy = mkPrebuiltBin {
        pname = "scrcpy";
        source = sources.scrcpy-x86_64-darwin;
        bins = [];
        mainProgram = "scrcpy";
        extraInstall = ''
          server=$(find . -maxdepth 4 -type f -name scrcpy-server | LC_ALL=C sort | head -n 1)
          bin=$(find . -maxdepth 4 -type f -perm -u+x -name scrcpy | LC_ALL=C sort | head -n 1)
          if [ -z "$bin" ] || [ -z "$server" ]; then
            echo "mkPrebuiltBin: scrcpy or scrcpy-server not found in archive" >&2
            find . -maxdepth 4 >&2
            exit 1
          fi
          install -Dm755 "$bin" "$out/libexec/scrcpy"
          install -Dm644 "$server" "$out/libexec/scrcpy-server"
          ln -s "$out/libexec/scrcpy" "$out/bin/scrcpy"
        '';
      };
    };
  in
    {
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
      # areofyl/fetch, plus a `fastfetch=<seconds>` config key: its info lines come
      # from fastfetch's own output (the user's fastfetch config, minus the logo)
      # instead of fetch's built-in fields, so the two can't drift apart. And a
      # `frames=<file>` key that plays a drawn animation instead of spinning a logo.
      # Used by home/tty/ascii/fetch.nix.
      areofyl-fetch = (self.callPackage "${inputs.areofyl-fetch}/nix/package.nix" {}).overrideAttrs (old: {
        patches = (old.patches or []) ++ [./areofyl-fetch-info.patch ./areofyl-fetch-frames.patch];
      });
      # lazyjj 0.6.1's `commander::files::tests::get_file_diff` insta snapshot
      # predates jujutsu 0.48.0's hunk header context (`@@ -0,0 +1,1 @@ AAA`).
      # nixpkgs-unstable already skips that test; only 26.05, paired here with the
      # prebuilt jujutsu, still runs it. Elsewhere keep the cached build.
      lazyjj =
        if super.stdenv.hostPlatform.system == "x86_64-darwin"
        then
          super.lazyjj.overrideAttrs (_: {
            doCheck = false;
          })
        else super.lazyjj;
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

              # Use the dedicated capture folder directly. A failed synchronous
              # Spotlight query otherwise marks even a successful scan as an error.
              # Keep Spotlight and the capture xattr filter for the shared Desktop.
              if [ -f src/server/src/services/screenshots/macos/macos-screenshot-provider.mm ]; then
                substituteInPlace src/server/src/services/screenshots/macos/macos-screenshot-provider.mm \
                  --replace-fail \
                    'const auto directory = screenshotDirectory();' \
                    'const auto directory = screenshotDirectory();
                    if (QDir(directory) != QDir(QStandardPaths::writableLocation(QStandardPaths::DesktopLocation)))
                      return readFiles({}, directory, false);' \
                  --replace-fail \
                    'if (hasCaptureAttribute(file.absoluteFilePath())) {' \
                    'if (folder != QDir(QStandardPaths::writableLocation(QStandardPaths::DesktopLocation)) || hasCaptureAttribute(file.absoluteFilePath())) {'
              fi
            '';
        });
    }
    // super.lib.optionalAttrs (super.stdenv.hostPlatform.system == "x86_64-darwin") intelDarwinBins;
}
