{
  lib,
  runCommand,
  python3,
  zstd,
  ffmpeg-headless,
  dejavu_fonts,
}: let
  python = python3.withPackages (ps: [ps.numpy ps.pillow]);
  logo = ../../../assets/qezta-fetch-logo.txt;

  spin = {
    name,
    flags ? [],
    nativeBuildInputs ? [],
  }:
    runCommand name {
      version = "1.0.0";
      nativeBuildInputs = [python] ++ nativeBuildInputs;
      meta = {
        description = "Spinning ASCII Qezta logo wallpaper loop, 32 s at 10 fps";
        license = lib.licenses.unfree; # HONCL-1.0, like the repo
        maintainers = with lib.maintainers; [DivitMittal];
        platforms = lib.platforms.unix;
      };
      # MP4s at the sizes the video players need.
      passthru = {
        video = mp4 "qezta-spin.mp4" [];
        phone = mp4 "qezta-spin-phone.mp4" ["--grid" "63x70" "--cell" "20" "--fill" "0.68"];
      };
    } ''
      python ${./spin.py} ${logo} ${name} ${lib.escapeShellArgs flags}
      mv ${name} $out
    '';

  mp4 = name: flags:
    spin {
      inherit name;
      flags = ["--font" "${dejavu_fonts}/share/fonts/truetype/DejaVuSansMono.ttf"] ++ flags;
      nativeBuildInputs = [ffmpeg-headless];
    };
in
  spin {
    name = "qezta-spin.asc";
    nativeBuildInputs = [zstd];
  }
