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

## On-demand packages (`infra.lazyPackages`)

`common/home/lazy-packages.nix` provides cross-platform deferred installation
wired to `deferred-apps` (Linux GUI + cross-platform CLI) and
`lib.custom.mkDeferredDarwinApp` (Darwin `.app` stubs + CLI shims).

Enable the full telemetry-tuned set on a host with:

```nix
infra.lazyPackages.enable = true;
```

Individual categories can be toggled independently (`cli`, `cad`, `creative`,
`office`, `browsers`, `wine`, plus `blender` for backwards compatibility):

- **`cli`** (Linux + Darwin): `oci-cli`, `ovhcloud-cli`, `muse-code-bin`,
  `tokei`, `gcalcli`, `czkawka-full`, `kondo`, `bitwarden-cli`,
  `proton-pass-cli`, `kubectl`, `k9s`, `lazydocker`, `pandoc`, `ntfy-sh`,
  `simplex-chat-cli`, plus `uvx`-backed `yt-dlp` and `spotdl`.
- **`cad`**: `kicad`, `freecad`, `blender`.
- **`creative`**: `calibre`, `gimp`, `musescore`, `inmusic-software-center` (Darwin).
- **`office`**: `libreoffice` (`onlyoffice` and `microsoft-excel` stay eager).
- **`browsers`**: `tor-browser`, `mullvad-browser` (`firefox` and `chrome` stay eager).
- **`wine`** (Darwin): `wine-staging`, plus `soloist` on `x86_64-darwin`.

Wrappers target the exact derivations selected at Home Manager evaluation time
without retaining their closures in the profile (`gcRoot = false`,
`iconTheme.enable = false`). First launch needs a substituter with the pinned
output, or a locally available `.drv` Nix can build. Keep using `comma` for
unplanned one-offs.

## Rebuild

```bash
hms   # Rebuild home config
hmst  # Rebuild with traces
```
