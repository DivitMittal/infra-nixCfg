# Home Directory

Home-manager module catalog defining the user-level environment, organized by domain and shared across every host in the fleet.

## Structure

```
home/
├── default.nix         # Standalone Home Manager flake entry
├── configurations.nix  # Host names, platforms, profiles, and extra modules
├── profiles.nix        # Shared full, ttyDev, headless, and tty module lists
├── comms/        # Email, IRC, RSS
├── dev/          # Development (JS, Python, cloud)
├── gui/          # GUI apps, desktop managers
├── media/        # Media players
├── tools/        # Utilities, productivity
├── tty/          # Terminal tools (shells, editors, multiplexers, VCS)
└── web/          # Browsers
```

## Usage

Edit `configurations.nix` to add a standalone home or change its profile.
Edit `profiles.nix` to change the modules shared by a profile.

Platform-specific subdirs (e.g., `gui/darwin/`, `gui/linux/`).
Auto-imported via `scanPaths`.
Host-specific overrides: `hosts/HOSTNAME/home/`

## On-demand packages (Linux GUI profiles)

`L1N` pilots `deferred-apps`: Blender has a desktop entry and `blender` is on
`PATH`, and `ncdu` is available as a CLI without a desktop entry. Both wrappers
target the exact derivations selected at Home Manager evaluation time. Other
profiles still install Blender normally, including the existing macOS cask.

Set `infra.lazyPackages.blender = true` to opt another Linux GUI profile into
deferred Blender. For other optional commands, enable `programs.deferredApps`
and use `cliPackages = [ pkgs.someTool ];` rather than adding the same package to
`home.packages`. Keep using `comma` for unplanned one-offs.

On a test profile, switch first and confirm Blender appears in the launcher and
`command -v ncdu` finds the wrapper. Launch Blender and run `ncdu --version` to
exercise first use. First launch needs a substituter with the pinned output, or a
locally available derivation Nix can build. The pilot does not pin downloads
against garbage collection, so a collected output will need to be realized
again. Previous eager generations can still keep Blender in the store, so use a
fresh test profile/store to distinguish first-run realization from reuse.

## Rebuild

```bash
hms   # Rebuild home config
hmst  # Rebuild with traces
```
