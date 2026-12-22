## Sanitized Qezta torus ASCII logo shared by Windows fetch tools (fastfetch, winfetch).
##
## Source: assets/qezta-fetch-logo.txt (chafa 16-color ASCII rendition of assets/qezta.png).
## Leaves the shared asset untouched (areofyl/fetch consumes it directly) while:
##   - stripping chafa's cursor hide/show sequences (\e[?25l, \e[?25h), which
##     otherwise add a trailing blank row and unhide the cursor early in winfetch
##   - dropping blank/ANSI-only rows (line 23 spaces + line 24 cursor restore)
##   - preserving all 16-color SGR escapes verbatim
{
  self,
  lib,
}: let
  esc = builtins.fromJSON ''"\u001b"'';
  stripCursorSeq = lib.replaceStrings ["${esc}[?25l" "${esc}[?25h"] ["" ""];
  # Drop rows containing only SGR escapes and whitespace.
  hasVisibleContent = line: builtins.match "(${esc}\\[[0-9;]*m|[[:space:]])*" line == null;
  # Strip SGR escapes to measure rendered column width.
  stripSgr = line:
    lib.concatStrings (builtins.filter builtins.isString (builtins.split "${esc}\\[[0-9;]*m" line));

  rawLines = lib.splitString "\n" (builtins.readFile (self + "/assets/qezta-fetch-logo.txt"));
  lines = builtins.filter hasVisibleContent (map stripCursorSeq rawLines);
  width =
    lib.foldl' (acc: line: let
      len = builtins.stringLength (stripSgr line);
    in
      if len > acc
      then len
      else acc)
    0
    lines;
in {
  inherit lines width;
  text = lib.concatStringsSep "\n" lines + "\n";
}
