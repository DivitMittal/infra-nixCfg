# M1 system keyboard

With Unexpected Keyboard (`juloo.keyboard2`) installed and the ADB shell granted
root through KernelSU, run from the repository root:

```sh
nix run .#m1-keyboard -- --serial SERIAL plan
nix run .#m1-keyboard -- --serial SERIAL apply
```

`plan` is read-only and returns exit code 3 if changes are pending. `apply`
manages the standalone app's layout using the same [TLTR XML](../keyboard/layout.xml)
as B1 and makes it the default input method for Android's owner user. It
updates and checks both the settings screen's preferences and the live input
method's direct-boot preferences. It does not modify Termux Launcher's
embedded layout or disable M1's other input methods.

## Kernel module management

M1's planned declarative root-module management should target ReSukiSU/KernelSU,
not B1's Magisk wrapper. The shared module format, `/data/adb/modules` layout,
and disable/remove markers are compatible, but installation and activation are
not interchangeable. M1 should use `ksud module install` (or the manager-supported
equivalent exposed by the installed ReSukiSU build), while B1 continues to use
`magisk --install-module`.

`m1-ksu` implements this boundary. Modules are declared in `ksu-modules.nix` (URL,
sha256, optional `enable`/`order`), fetched into the Nix store by hash, and passed to
`ksu.py` as its manifest. Run `nix run .#m1-ksu -- --serial SERIAL plan` (or `apply`).
Planning exits 3 for a missing module, hash drift, or
enabled-state drift. Apply uses `ksud module install`, then `enable` or
`disable`, and records the ZIP SHA-256 in `/data/adb/infra-nixcfg/<id>.sha256`
(outside the module, since Zygisk Next flags extra files as corruption). A
metamodule (NoMount) blocks further installs until reboot, so a fresh phone needs
apply, reboot, apply. It neither removes undeclared modules
nor reboots M1. A module that changes
`system/` also needs the appropriate KernelSU metamodule before its files can be
mounted. Modules should remain staged until an explicit reboot unless the selected
module and installed ReSukiSU version both support hot installation. Do not treat
a Magisk module ZIP as automatically installable or behavior-compatible on M1.

The November 27, 2026 Nord inventory (`009c1db3`) recorded root module IDs only.
It included `zygisksu`, but did not capture its display name or version. Both
NeoZygisk and Zygisk Next use that same ID; M1 now pins NeoZygisk. Vector
(`zygisk_vector`) is the framework, not the APKs and per-app scopes it manages. The separate April
1, 2026 LSPosed export in the Nord backup is a historical scope snapshot, not
the final on-device configuration. Nothing in `m1-ksu` restores those scopes.
Reboot after `m1-ksu apply` to activate a staged `zygisksu` replacement. If
NeoZygisk must be rolled back, restore the previous Zygisk Next URL and hash
from git, apply it with the same module ID, and reboot again.

`device.nix` and `apps.lock.json` pin WAEnhancer, InstaEclipse, and Telegami.
Build `nix build .#m1-vector-scopes` to get one gzip backup per APK, generated
from `vector-scopes.nix`. Use Vector Manager's Restore action for only the
modules whose target apps are present. The historical Android `system` scope
is deliberately not restored. Telegami's recorded target is Cherrygram, not
the standard Telegram APK. These files do not restore private module settings.
The Nord's `Download/Backups` directory contains encrypted WhatsApp stickers
and payment backgrounds; it is not a second LSPosed scope export.

## Android release source updates

Run `android-sources-update` in the repo devshell and review the diff under
`hosts/android/_sources/` before committing. This updates Termux Launcher's
`nix-v*` arm64 APK and KernelSU modules with predictable release asset names. It
does not change install order, enablement, or anything on the phone. Modules
without predictable asset names still have explicit pins in `ksu-modules.nix`.
AERA plugins, kernel images, recovery images, and OTAs are not tracked here.
If tag discovery returns HTTP 401, check the GitHub entry in `~/.netrc` or
pass `--keyfile` with a valid nvchecker GitHub token.

For a Termux URL change, also refresh the APK lock with
`nix run .#android-rebuild -- update --flake .#M1 --lock hosts/android/M1/apps.lock.json`.
The `m1-termux-source-lock` flake check compares the URL and SHA-256. Review the
signing certificate for changes before deploying. Review new KernelSU archives and run
`m1-ksu plan` separately before applying them.

## AERA recovery palette

Edit [aera-theme.nix](aera-theme.nix) to set AERA's native preset, six-digit
accent color (without `#`), and themed home icons. The initial values preserve
M1's Graphite/cyan palette. Fonts, wallpapers, and other settings remain unmanaged.

Boot M1 into AERA, unlock `/data` on the phone, then run from the repository root:

```sh
nix run .#m1-aera-theme -- --serial SERIAL plan
nix run .#m1-aera-theme -- --serial SERIAL apply
```

`plan` is read-only and exits 3 on drift. `apply` replaces only the managed
keys in the native preferences and early UI cache, preserving unrelated settings
and file metadata. No flash, reboot, or passcode handling is performed. Re-enter
recovery to load the palette, including on the passcode screen. To roll back,
revert the theme values in Nix and apply again.

### Recovery plugins

[aera-plugins.nix](aera-plugins.nix) pins the approved SysInfo and Atkinson
Hyperlegible Next releases. Build with `nix build .#m1-aera-plugins`. With
storage unlocked in AERA, copy the two `.aerap` files into `Download/AERA-plugins`
and open each in AERA's package picker. Use **Install plugin**, not a partition
flash, and stop if either package is flagged unofficial. This nightly does not
support plugin installation by CLI. Select Atkinson in Theme Engine after install.

## Root grants

[ksu-root.nix](ksu-root.nix) lists the only apps allowed root in the KernelSU-Next
manager. `m1-ksu plan` shows grant/revoke drift and `m1-ksu apply` writes App
Profiles via `ksud profile set`, revoking root from every unlisted app.
`com.android.shell` is never touched so adb deploys keep working.

## zygisk-detach list

[zygisk-detach.nix](zygisk-detach.nix) is the exact set of apps hidden from Play
Store updates. `m1-ksu apply` serializes it with the module's own `detach`
binary into `/data/adb/zygisk-detach/detach.bin` and restarts Play Store.
