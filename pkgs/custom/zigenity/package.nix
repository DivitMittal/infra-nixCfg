{
  lib,
  stdenv,
  fetchzip,
  linkFarm,
  pkg-config,
  autoPatchelfHook,
  sdl3,
  freetype,
  custom,
}: let
  version = "0.9.0";
  zig = custom.zig-0_17-bin;

  deps = linkFarm "zigenity-${version}-zig-deps" [
    {
      name = "dvui-0.6.0-dev-AQFJmbU4BAEhlnv12_C6RoFnnu4GDDe2O7ZRX2jaC1dG";
      path = fetchzip {
        url = "https://github.com/david-vanderson/dvui/archive/bed60d8693f510508a70675fb53d4c248fa16cac.tar.gz";
        hash = "sha256-WSTLENZhm2804FXaSri87tlAHHJz8HPso/W1oEyn6/g=";
      };
    }
    {
      # Non-lazy in dvui's build.zig.zon even when building the sdl3 backend.
      name = "SDL-2.32.10-JToi3xC4EgGM3LoxNyhO43XUlxVJB_UJsergwVPDOgKi";
      path = fetchzip {
        url = "https://github.com/david-vanderson/SDL/archive/e380c4407137204f5746cf7bd6b4c5190504ed3f.tar.gz";
        hash = "sha256-muiDtEvructKV3LRHqylnmEZ/UK02Tq7qsFO6xQrIIM=";
      };
    }
    {
      name = "translate_c-2.0.0-Q_BUWltOBwBYABF84EUL208pIFeUIwbBs29FmVBaafN5";
      path = fetchzip {
        url = "https://codeberg.org/ziglang/translate-c/archive/02ff0c523fb92a38939b04d0145c4a9602a74d56.tar.gz";
        hash = "sha256-13iPyWXUhBQXhF7AKbzKwrVdIrDQrMBNL8OfMyFdde0=";
      };
    }
    {
      name = "aro-0.0.0-JSD1QtuBNwCASyBtNF3pqTl_W3oAJQGEVyFAtrBSE_Pa";
      path = fetchzip {
        url = "https://codeberg.org/ziglang/arocc/archive/d0c8c4d9c55daa7ef6e40cf0f630a5b5e900989b.tar.gz";
        hash = "sha256-dXITkdmanCYe4DpTzBDRtL0JdEeAyV4Qwlon5ndznHM=";
      };
    }
  ];
in
  stdenv.mkDerivation {
    pname = "zigenity";
    inherit version;

    src = fetchzip {
      url = "https://codeberg.org/r4gus/zigenity/archive/${version}.tar.gz";
      hash = "sha256-WPRKqneA1bd4JGZ2Ux1O1AbgiKFcU4bN3xzHeFL0JJ0=";
    };

    nativeBuildInputs = [
      zig
      pkg-config
      autoPatchelfHook
    ];

    buildInputs = [
      sdl3
      freetype
    ];

    postPatch = ''
      # zigenity does not use dvui's tree-sitter or svg2tvg integrations; disable
      # them so dvui does not pull extra lazy deps during the offline build.
      substituteInPlace build.zig \
        --replace-fail \
          '.{ .target = target, .optimize = optimize, .backend = .sdl3 },' \
          '.{ .target = target, .optimize = optimize, .backend = .sdl3, .@"tree-sitter" = false, .tvg = false },'
    '';

    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      export ZIG_GLOBAL_CACHE_DIR="$TMPDIR/zig-cache"
      export ZIG_LOCAL_CACHE_DIR="$TMPDIR/zig-local-cache"
      zig build \
        --system ${deps} \
        --release=small \
        -Dcpu=baseline \
        -fsys=sdl3 \
        -fsys=freetype \
        --prefix "$out"
      runHook postInstall
    '';

    meta = {
      description = "Zenity-compatible Linux dialog helper written in Zig (used by PassKeeZ)";
      homepage = "https://codeberg.org/r4gus/zigenity";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
      mainProgram = "zigenity";
    };
  }
