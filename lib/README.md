# Lib Directory

Shared library functions and the platform's single source-of-truth design-system data, consumed across the flake.

## Contents

```
lib/
├── aqua.nix                # mkAquaBin: package a pinned Aqua registry asset with Nix
├── custom.nix              # lib.custom.* helpers (mkZbxBin, mkUvxBin, mkBunxBin, mkNixRunBin, mkDeferredDarwinApp, scanPaths)
├── deferred-darwin-app.nix # mkDeferredDarwinApp: lightweight macOS .app stub + CLI shims
├── palette.nix             # Source-of-truth cyberpunk palette (base16 + fonts + opacity + wallpaper)
└── systemd-lint.nix        # Warnings for unit settings that systemd ignores, and units that clash
```

## `aqua.nix` — pinned release binaries

Use Aqua only when updating a package. Check in the input spec and generated
JSON manifest, then call the helper wherever you opt in:

```nix
lib.custom.mkAquaBin pkgs ./tests/fixtures/aqua-jq.json
```

The helper selects by `pkgs.stdenv.hostPlatform.system`, fetches the fixed-output
asset with `pkgs.fetchurl`, and installs one executable into `$out/bin`.
Unsupported systems fail explicitly. Aqua is not needed to evaluate, build,
or run the resulting package. The jq example is a fixture, not a replacement
for any existing jq package.

To update the fixture, edit its spec and run from the repository root with
Python 3 and Aqua (tested with Aqua 2.64.0):

```sh
python3 utils/update-aqua-manifest.py tests/fixtures/aqua-jq-spec.json tests/fixtures/aqua-jq.json
git diff -- tests/fixtures/aqua-jq-spec.json tests/fixtures/aqua-jq.json
```

The spec pins the standard registry `registryRef`, Aqua `package` (`owner/repo`),
and release `tag`. `pname` is the installed binary name and `version` is the Nix
package version. `platforms` maps Nix systems to exact release asset filenames
and formats. For `tar.gz`, include `executable`, the path inside the extracted
archive. Raw binaries need no archive path. Use assets that already run on the
target platform without extra libraries or patching.

The updater invokes `aqua update-checksum` in a temporary directory, then
requires each selected asset to appear in Aqua's generated SHA-256 lockfile.
It emits GitHub release URLs and Nix SRI hashes. Review the diff, especially
unexpected hash changes for an unchanged tag. This deliberately supports
GitHub release assets only, not arbitrary Aqua installers, archive layouts
requiring post-processing, or Aqua's runtime verification policies.

Both are flake checks: `nix build .#checks.<system>.tests-aqua` (native smoke
test) and `.#checks.<system>.tests-aqua-updater` (offline updater tests).

## `custom.nix` — helpers

Extends nixpkgs' `lib` via `flake.nix → specialArgs.lib`. Access at call sites as `lib.custom.<helper>`.

| Helper      | Purpose                                                                                                                      |
| ----------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `mkZbxBin`  | Wrap a Homebrew formula in `pkgs.writeShellScriptBin` running it ephemerally via `zerobrew`. Darwin-only.                    |
| `mkUvxBin`  | Wrap a Python tool in `pkgs.writeShellScriptBin` running it ephemerally via `uv tool run`.                                   |
| `mkBunxBin` | Run an npm CLI on demand via `bunx --package`, with Node available for its shebang.                                          |
| `scanPaths` | Auto-import all `.nix` files in a directory (excluding `default.nix`). **Deprecated** — use `inputs.import-tree` everywhere. |

The first three are partially-applied with `pkgs` inside `flake/builders/mkCfg.nix` so call sites only need to pass the formula/tool name and arguments.

## `palette.nix` — theme source of truth

A single attrset describing the entire visual identity. Imported by every themed module.

```nix
{pkgs}: rec {
  base16Scheme = { base00 = "000000"; … base0F = "b266ff"; };   # 16 hex strings
  opacity      = { terminal = 0.85; popups = 0.92; … };
  fonts        = { monospace = { package = …; name = "…"; }; … };
  wallpaper    = ../assets/pitch-black.png;
  polarity     = "dark";
}
```

### How the palette propagates

```mermaid
flowchart LR
  palette[("<b>lib/palette.nix</b>")]

  palette --> sH["common/home/stylix.nix<br/>homeManagerModules.stylix"]
  palette --> sN["common/hosts/nixos/stylix.nix<br/>nixosModules.stylix"]
  palette --> sD["common/hosts/darwin/stylix.nix<br/>darwinModules.stylix"]
  palette --> noc["home/gui/linux/noctalia.nix<br/>(direct color mapping)"]
  palette --> wez["home/gui/emulators/wezterm.nix<br/>(generates cyberpunk.toml)"]

  sH --> tH["bat · btop · fzf · gtk · qt<br/>firefox · helix · fish<br/>dunst · mako · niri · …"]
  sN --> tN["TTY console · GDM/SDDM<br/>plymouth · system GTK"]
  sD --> tD["nix-darwin system bits"]
  noc --> tNoc["noctalia-shell<br/>(Wayland desktop)"]
  wez --> tWez["wezterm color scheme<br/>via term-nixCfg"]
```

### Retuning the palette

Change a hex in `palette.nix` and rebuild — every consumer downstream updates. The one out-of-tree consumer is `term-nixCfg/wezterm/options.lua`, which references the scheme by name (`config.color_scheme = "cyberpunk"`) and only needs editing if `window_background_opacity` should mirror a changed `opacity.terminal`.
