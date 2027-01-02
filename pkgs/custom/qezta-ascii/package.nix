# The Qezta logo in ASCII, moving like the original: its spikes reach in and out
# while the ring stays still. One 15.8 s loop at 10 fps, for qezta-wall
# (wall.qwl, and its first frame as wall.png) and areofyl/fetch
# (fetch/<columns>.txt, fetch/logo.txt).
# cells.npz holds the characters; ./trace.py says how it was made.
{
  lib,
  runCommand,
  python3,
  cascadia-code,
}:
runCommand "qezta-ascii" {
  version = "1.0.0";
  nativeBuildInputs = [(python3.withPackages (ps: [ps.numpy ps.pillow]))];
  meta = {
    description = "Animated ASCII Qezta logo for qezta-wall and areofyl/fetch";
    license = lib.licenses.unfree; # HONCL-1.0, like the repo
    maintainers = with lib.maintainers; [DivitMittal];
    platforms = lib.platforms.unix;
  };
} ''
  python ${./expand.py} ${./cells.npz} $out \
    --font ${cascadia-code}/share/fonts/truetype/CascadiaCode-SemiBold.ttf
''
