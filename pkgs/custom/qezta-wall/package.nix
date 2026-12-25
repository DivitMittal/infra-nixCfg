{
  lib,
  stdenv,
  pkg-config,
  wayland-scanner,
  wayland,
  wayland-protocols,
  wlr-protocols,
}: let
  inherit (stdenv.hostPlatform) isDarwin;
in
  stdenv.mkDerivation {
    pname = "qezta-wall";
    version = "1.0.0";
    src = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [./loop.h ./wayland.c ./cocoa.m];
    };

    strictDeps = true;
    nativeBuildInputs = lib.optionals (!isDarwin) [pkg-config wayland-scanner];
    buildInputs = lib.optionals (!isDarwin) [wayland];

    buildPhase =
      if isDarwin
      then ''
        $CC -O3 -Wall -fobjc-arc cocoa.m -o qezta-wall \
          -framework Cocoa -framework IOKit -framework IOSurface -framework QuartzCore
      ''
      else ''
        protocol() {
          wayland-scanner client-header "$1" "$2.h"
          wayland-scanner private-code "$1" "$2.c"
        }
        protocol ${wlr-protocols}/share/wlr-protocols/unstable/wlr-layer-shell-unstable-v1.xml wlr-layer-shell-unstable-v1
        protocol ${wayland-protocols}/share/wayland-protocols/stable/viewporter/viewporter.xml viewporter
        protocol ${wayland-protocols}/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml xdg-shell
        $CC -O3 -Wall -Dnamespace=namespace_ wayland.c viewporter.c wlr-layer-shell-unstable-v1.c xdg-shell.c \
          -o qezta-wall $(pkg-config --cflags --libs wayland-client)
      '';

    installPhase = ''
      install -Dm755 qezta-wall $out/bin/qezta-wall
    '';

    meta = {
      description = "Plays a pre-rendered character loop as the wallpaper, on macOS and wlr-layer-shell compositors";
      license = lib.licenses.unfree; # HONCL-1.0, like the repo
      maintainers = with lib.maintainers; [DivitMittal];
      platforms = lib.platforms.linux ++ lib.platforms.darwin;
      mainProgram = "qezta-wall";
    };
  }
