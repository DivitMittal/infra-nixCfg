## Keep transitive flake inputs alive in the Nix store across GC runs so
## offline and incremental evaluations do not re-fetch sources.
##
## - nix-darwin does not define `system.extraDependencies`, so this module is
##   gated to Linux (NixOS) via `hostPlatform.isLinux` (using `options` at the
##   top level of a module causes infinite recursion in `lib.evalModules`).
## - Skipped on ISO/netboot images (`isoImage`/`netboot`) and containers so
##   published or ephemeral images do not bundle all transitive flake inputs.
## - Excludes private `git+ssh` inputs so their source trees are never added
##   to host system closures or pushed to binary caches (e.g. Attic).
{
  config,
  hostPlatform,
  lib,
  options,
  self,
  ...
}: let
  excludedInputs = [
    "infra-nixCfg-secrets"
    "quant-nixCfg"
  ];

  # Depth-first traversal of flake inputs with O(1) cycle/dedup tracking on
  # context-free store path keys (follows cycles and shared dependencies).
  collectInputs = root: let
    go = acc: attrs:
      builtins.foldl' (
        state: child: let
          hasOut = builtins.isAttrs child && child ? outPath;
          key =
            if hasOut
            then builtins.unsafeDiscardStringContext (toString child.outPath)
            else null;
        in
          if !hasOut || state.seen ? ${key}
          then state
          else let
            next = {
              seen = state.seen // {${key} = true;};
              paths = state.paths ++ [child.outPath];
            };
          in
            go next (child.inputs or {})
      )
      acc
      (builtins.attrValues attrs);
  in
    (go {
        seen = {};
        paths = [];
      }
      root)
    .paths;

  publicInputs = lib.removeAttrs (self.inputs or {}) excludedInputs;
  enabled =
    !(options ? isoImage)
    && !(options ? netboot)
    && !(config.boot.isContainer or false);
in
  lib.optionalAttrs hostPlatform.isLinux {
    system.extraDependencies = lib.mkIf enabled (collectInputs publicInputs);
  }
