{
  lib,
  stdenv,
  fetchzip,
  linkFarm,
  makeWrapper,
  autoPatchelfHook,
  custom,
}: let
  version = "0.8.3";
  zig = custom.zig-0_17-bin;
  inherit (custom) zigenity;

  deps = linkFarm "passkeez-${version}-zig-deps" [
    {
      name = "uuid-0.7.0-oOieIcagAABw5U255XPVd__vLuCZetL_ZN18vPM86Yk4";
      path = fetchzip {
        url = "https://codeberg.org/r4gus/uuid-zig/archive/0.7.0.tar.gz";
        hash = "sha256-iQiF4LM3aVdEpz+PbvjE1nEjL15NNUWtXIbuqWYwBlQ=";
      };
    }
    {
      name = "kdbx-0.7.0-eJXZBMIUDABoZVail-5E0n-BtWTSdT7iygyf1SycZh86";
      path = fetchzip {
        url = "https://codeberg.org/r4gus/kdbx/archive/3d30dbfc8e3645eee937e1ffed1f731245b6d391.tar.gz";
        hash = "sha256-8ZRVHJskcZuLBb1Vx8UtZq6qrNojdAqOesw0GPBE8ig=";
      };
    }
    {
      name = "keylib-0.11.0-mbYjkz4hDAC-3slFfdmZj1qmbImYO-rOcchkgCIaph8U";
      path = fetchzip {
        url = "https://codeberg.org/r4gus/keylib/archive/5b3bed6e0e80a0dd1f9f16321c952f41a2128549.tar.gz";
        hash = "sha256-yX7D6ycOxp4MYlLSxzq7S6IQ1ZObLItmXfpbGLVIvkk=";
      };
    }
    {
      name = "nightwatch-1.0.0-uXzeH1ALAwAr6LLM0H1Z0aBO_a5gpxQ1YsXpdlh3Xv6U";
      path = fetchzip {
        url = "https://codeberg.org/neurocyte/nightwatch/archive/023e79f52bde36ac8fa4c967bd8333b14efb93cc.tar.gz";
        hash = "sha256-bETu3QycNnUXeR33fQ04L0p4nLC99b7mUPdX6/3NnUw=";
      };
    }
    {
      name = "zbor-0.23.0-kr-CoKE1BACmAxW7UOhhNNMekDYMNGsoyKai6zpoSjmO";
      path = fetchzip {
        url = "https://codeberg.org/r4gus/zbor/archive/0.23.0.tar.gz";
        hash = "sha256-loiKjTYbytcgawSvvY/ibeX+mRnkZdPLYv0T5YCIdmM=";
      };
    }
    {
      name = "hidapi-0.3.0-NHRObgANAADHPmaiSsM5EBzz1VjXKFhkK8ooTwGhWmic";
      path = fetchzip {
        url = "https://codeberg.org/r4gus/hidapi/archive/92cd9c9dfd37bfd94d87095d31483cab30d9dcfbfdd461e19be9611795b16a32.tar.gz";
        hash = "sha256-FLhgLybrtBXcm2PfcqWmMC1yTHyLHOgCwS1oqzNrw6Q=";
      };
    }
    {
      name = "N-V-__8AAKXSHQCB0FVZzzzOcHC_Tre4lwphok8pDQXIZGR2";
      path = fetchzip {
        url = "https://github.com/libusb/hidapi/archive/a7587175f35ddcbdfb1ce5a1e4dd7a268699ba7f.tar.gz";
        hash = "sha256-w4oxg/7sakI4wzdWOqY5zx3TmMnBvLdR2UVp3eBG/e8=";
      };
    }
    {
      name = "clap-0.12.0-oBajB4XpAQCF1WRKnD5KOKPsnwwT_NNdAJ7Ww3irYJac";
      path = fetchzip {
        url = "https://github.com/Hejsil/zig-clap/archive/05faf3905e8548f5cc269a8836e154065e70128d.tar.gz";
        hash = "sha256-8d5Rs7mwjSSr3qA0MpanIBo7ZbgAwm3u12/j0JhnZNg=";
      };
    }
    {
      name = "dishwasher-2.0.0-aXVBybymAQDzgein7twdj39GDRWJeTeG9tYAe11_G45p";
      path = fetchzip {
        url = "https://github.com/edqx/dishwasher/archive/f25e60da10e9d374017f23e829b782496d4f0331.tar.gz";
        hash = "sha256-XJS07jTjgD67JLaXeSHYFfOI/jNRoQUvlLQebwapzZ0=";
      };
    }
    {
      name = "translate_c-2.0.1-Q_BUWmVOBwDWdxpDb7n6-LpMznKteZvXbL_4r6DxB2_d";
      path = fetchzip {
        url = "https://codeberg.org/ziglang/translate-c/archive/f978dca0f2b2a782d06591989e80aae7c74d0183.tar.gz";
        hash = "sha256-X0fXzoOi6cKm+IBRINgzKpWBwBr8S3qeinajzm+aJEU=";
      };
    }
    {
      name = "aro-0.0.0-JSD1QqKGNwALqBes402gHE7CP3Ga6xHS1J4mjThB3ro4";
      path = fetchzip {
        url = "https://codeberg.org/ziglang/arocc/archive/ffddc972f7a208bd6e254c27465407270fd8b60c.tar.gz";
        hash = "sha256-tuGdFncT5/t5SoyASLtfc+VxKk3xZ6zKVaY6FY2BemY=";
      };
    }
    {
      name = "translate_c-2.0.2-Q_BUWvBNBwBgPKQJPblip6M7AHNK_IPNPmyv4rSIQMQc";
      path = fetchzip {
        url = "https://codeberg.org/ziglang/translate-c/archive/c11030012dc325d446474d17b78c242fd1d622ec.tar.gz";
        hash = "sha256-Rg+ivGHlmTjTlLrfKrbqjEF0xalcIItUfeUaLH/UgTM=";
      };
    }
    {
      name = "aro-0.0.0-JSD1QvCRNwC2O1Jkop9TO6sXb1U1vhrH8FnYK1VdEMKn";
      path = fetchzip {
        url = "https://codeberg.org/ziglang/arocc/archive/630d99ed60fe61ccabe721f1af60881f8b2adde3.tar.gz";
        hash = "sha256-lG+T8svTkI3pHJrgTNccZS5sU2pMOMTs2gZ8qbTH5dQ=";
      };
    }
  ];
in
  stdenv.mkDerivation {
    pname = "passkeez";
    inherit version;

    src = fetchzip {
      url = "https://codeberg.org/r4gus/PassKeeZ/archive/${version}.tar.gz";
      hash = "sha256-KawYWtjhNxf1+N/J4GjQj3IyNgVz3Y17gugljYDut2Q=";
    };

    nativeBuildInputs = [
      zig
      makeWrapper
      autoPatchelfHook
    ];

    postPatch = ''
        # Only build the headless UHID daemon; drop the optional dvui/SDL3 GUI manager
        # target so passkeez itself has no graphics build dependencies.
        substituteInPlace build.zig \
          --replace-fail '    const dvui_dep = b.dependency(
          "dvui",
          .{
              .target = target,
              .optimize = optimize,
              .backend = .sdl3,
          },
      );' "" \
          --replace-fail '    const manager_exe = b.addExecutable(.{
          .name = "passkeez-gui",
          .root_module = b.createModule(.{
              .target = target,
              .optimize = optimize,
              .root_source_file = b.path("src/gui.zig"),
              .imports = &.{
                  .{ .name = "client", .module = keylib_dep.module("clientlib") },
                  .{ .name = "kdbx", .module = kdbx_dep.module("kdbx") },
                  .{ .name = "uuid", .module = uuid_dep.module("uuid") },
                  .{ .name = "dvui", .module = dvui_dep.module("dvui_sdl3") },
              },
          }),
      });
      const install_step = b.addInstallArtifact(manager_exe, .{});
      const manager_step = b.step("gui", "Compile the PassKeeZ password manager GUI application");
      manager_step.dependOn(&install_step.step);' ""

        substituteInPlace build.zig.zon \
          --replace-fail '        .dvui = .{
              .url = "git+https://github.com/david-vanderson/dvui#bed60d8693f510508a70675fb53d4c248fa16cac",
              .hash = "dvui-0.6.0-dev-AQFJmbU4BAEhlnv12_C6RoFnnu4GDDe2O7ZRX2jaC1dG",
          },' ""

        # Point icon paths at our Nix store output instead of /usr/share/passkeez.
        substituteInPlace src/main.zig src/State.zig \
          --replace-fail "/usr/share/passkeez" "$out/share/passkeez"

        # Allow a read-only Home Manager symlink at ~/.passkeez/config.json: fall back
        # to read_only if opening read_write is denied by the Nix store.
        substituteInPlace src/Config.zig \
          --replace-fail 'if (e != error.FileNotFound) return e;' \
            'if (e == error.AccessDenied or e == error.ReadOnlyFileSystem) break :blk try conf_dir.openFile(io, config_name, .{ .mode = .read_only });
          if (e != error.FileNotFound) return e;'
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
        --prefix "$out"
      mkdir -p "$out/share/passkeez"
      cp src/static/*.png "$out/share/passkeez/"
      wrapProgram "$out/bin/passkeez" \
        --prefix PATH : "${lib.makeBinPath [zigenity]}"
      runHook postInstall
    '';

    meta = {
      description = "Linux UHID FIDO2/Passkey virtual authenticator backed by KDBX4";
      homepage = "https://codeberg.org/r4gus/PassKeeZ";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
      mainProgram = "passkeez";
    };
  }
