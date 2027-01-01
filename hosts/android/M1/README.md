# M1 (OnePlus 15R, Android)

Android/adb-level state for M1. The Termux/nix-on-droid side lives in
`hosts/droid/M1`. Run every command from the repository root.

```
M1/
├── device.nix              # nix-android: apps, default-app roles
├── apps.lock.json          # APK lock (url, sha256, signer) for device.nix
├── koreader/               # m1-koreader: reading workflows and FastReader RSVP
├── kernelsu/               # m1-ksu values: modules, root grants, zygisk-detach list
│   ├── modules.nix         # (reconciler: nix-android-extensions modules/kernelsu/ksu.py)
│   ├── root.nix
│   └── zygisk-detach.nix
├── keyboard/               # m1-keyboard: Unexpected Keyboard as system IME
│   ├── keyboard.py
│   └── test_keyboard.py
├── recovery/               # m1-aera-theme / m1-aera-plugins: AERA recovery
│   ├── theme.nix
│   ├── plugins.nix
│   ├── aera_theme.py
│   └── test_aera_theme.py
└── vector/                 # Vector (LSPosed) module scopes, enforced by m1-ksu
    └── scopes.nix
```

Retired pins stay in their file as comments (with `absent = true` where the
tool must also uninstall them) so they can be restored by uncommenting.

## Apps and default apps

[device.nix](device.nix) declares installed apps and `android.defaultApps`
(browser, home, dialer, sms). Apply with
`nix run .#android-rebuild -- switch --flake .#M1 --serial SERIAL`.

KOReader's plugins and shared-storage settings are installed separately. See
[M1 KOReader](koreader/README.md) for FastReader (RSVP), KOAssistant, and the
review, deploy, and verify steps.

### RikkaHub (CLIProxyAPI client)

`me.rerere.rikkahub` installs from its GitHub release APK. After the app has
initialized its settings, `m1-rikkahub` configures the `CLIProxyAPI (T3)` OpenAI
provider at `http://192.168.2.8:8317/v1` and seeds two chat models if empty.
It preserves other providers, does not change the default chat model, and
backs up the private settings file before writing. It only supports 3.3.4.

```sh
nix run .#m1-rikkahub -- --serial SERIAL plan < /path/to/private-api-key
nix run .#m1-rikkahub -- --serial SERIAL apply < /path/to/private-api-key
```

For troubleshooting or a manually configured OpenAI provider:

- Base URL: `http://192.168.2.8:8317/v1`, on the LAN or anywhere over the
  tailnet (T3 is not a tailnet node; M1 accepts T1's `192.168.2.0/24` subnet
  route). `http://T3.lan:8317/v1` also works once `.lan` split DNS resolves.
- API key: the `access.api-keys` entry in `hosts/nixos/T3/cliproxyapi.nix`.
- Fetch models from the provider page, then pick defaults.

For tailnet access, T3 must be logged into the same tailnet as M1 and its
updated firewall configuration must be applied (`hts` on T3). An active
`tailscaled` service alone does not imply enrollment. On M1, verify that
`/v1/models` returns HTTP 401 without a key and HTTP 200 with the key before
troubleshooting RikkaHub's provider settings.

### RexPocket (Rex hosts)

Hosts and preferences are declared in `extensions.nix` (`extensions.rexpocket`)
and written into the app's SharedPreferences over root, so nothing is typed on
the phone. After the APK is installed:

```sh
nix run .#m1-rexpocket -- --serial SERIAL plan
nix run .#m1-rexpocket -- --serial SERIAL apply
```

Declared hosts replace entries with the same ID. Hosts added by hand in the
app are kept. `L1` connects over HTTPS to L1's built-in Rex Tailscale node
(`l1-rex.tail631d03.ts.net`) through M1's external Shellscaled tailnet. Besides
T3's LAN listener, `T3 (SSH)` (tailnet fallback), T2 and VPS0-2 are SSH hosts
as `div`, which runs Rex. Nothing secret is declared: enter the password or
private key on the phone and confirm the host-key fingerprint on first connect. Both are sealed/stored on the device and kept across
`apply` as long as the host's ID, address, port and user stay the same.
Changing any of those clears them. Last probe from M1: T3 tailnet and VPS2
answered SSH; T2 (LAN), VPS0 and VPS1 did not. T3's listener and firewall:
[docs/rex.md](../../../docs/rex.md).

### Syncthing

Nix-on-Droid runs headless Syncthing as UID `10062`, with private state in
`~/.local/state/syncthing`. The `default` folder shared with L1 remains at
`/storage/emulated/0/Sync`. Android deployment does not install or pair a
sync app. Keep `com.termux.launcher.nix` on the Doze allowlist.

### DAVx5

`extensions.davx5` adds calendar and contact accounts to DAVx5 from the mail
accounts Thunderbird uses. App passwords come from L1's `mail-pass` helper at run
time. `check` needs no phone, shows what each account offers and fails when one lacks
its calendars or contacts:

```sh
nix run .#m1-davx5 -- check
nix run .#m1-davx5 -- --serial SERIAL plan
nix run .#m1-davx5 -- --serial SERIAL apply --only ACCOUNT
nix run .#m1-davx5 -- --serial SERIAL apply
```

`apply` opens DAVx5's login screen, filled in, for each account that is missing.
Keep the phone unlocked and tap Login, then Finish. Collections start syncing by
themselves, except Zoho's calendar, which needs one tick in DAVx5. Accounts already
in DAVx5 are left alone. Accounts on OAuth
(Google or Microsoft 365) have no app password and are not covered.

### EnforceDoze

`extensions.enforcedoze` sets the app's switches and adds packages to Android's
Doze allowlist (what the in-app whitelist screen edits). `android-rebuild switch`
grants `DUMP`, `WRITE_SECURE_SETTINGS` and `READ_LOGS`, and exempts the app from
battery optimization. Root stays in [kernelsu/root.nix](kernelsu/root.nix).

```sh
nix run .#m1-enforcedoze -- --serial SERIAL plan
nix run .#m1-enforcedoze -- --serial SERIAL apply
```

The allowlist is additive, so removing a package here does not take it off the
phone. Radios, sensors, biometrics and battery saver are left alone: ColorOS
already dozes, and cutting Wi-Fi or data would drop the apps the allowlist keeps
awake. Stats and logcat collection are off.

### Vector module settings

`extensions.vector` sets switches inside WaEnhancer, InstaEclipse and Telgami.
Scopes stay in [vector/scopes.nix](vector/scopes.nix) and are applied by `m1-ksu`.
The keys come from the pinned builds (WaEnhancer 1.7.2, InstaEclipse 0.8.2,
Telgami 3.3.4). Only declared keys are written, so removing one leaves the phone
as it is.

```sh
nix run .#m1-vector -- --serial SERIAL plan
nix run .#m1-vector -- --serial SERIAL apply
```

WaEnhancer's live Ghost Mode, Freeze Last Seen and Do Not Disturb toggles are
kept in WhatsApp, not in the module's own prefs, so they are not set here. The
declared WaEnhancer keys hide read receipts, played receipts, status views and
typing. InstaEclipse gets the same kind of hiding (seen, typing, screenshots,
stories, view-once, vanishing and unsent messages) plus ad and analytics
blocking. It does not get location, device or profile spoofing, and it does not
hide parts of the app.

Telgami's switches are not a file inside the app. They live in Vector's module
database, which is what Telegram reads. The declared ones hide online status,
typing, story views and seen status, keep disappearing media, and block ads.
Nothing that marks messages, fakes Premium or unlocks channel features is set.
Apply stops Telegram, because a running copy keeps the values it read at start.

Apply restarts each module app. WaEnhancer is opened afterwards because WhatsApp
only sees settings after WaEnhancer's own process mirrors them. Restart WhatsApp
and Instagram for a change to reach a running app.

### Titanium extensions and policies

`extensions.titanium` writes one Web Store update declaration per extension to
Titanium's external extension loader directory. It refuses to overwrite a
different existing declaration, leaves unlisted files alone, and does not edit
browser preferences. Apply stops Titanium if it changes declarations. Reopen
Titanium and allow it time to fetch the extensions before running `verify`.

```sh
nix run .#m1-titanium -- --serial SERIAL plan
nix run .#m1-titanium -- --serial SERIAL apply
nix run .#m1-titanium -- --serial SERIAL verify
```

Android 17 on M1 enables app restrictions coexistence. The restrictions API
returned an empty bundle even after Android's legacy setter wrote a test
policy. M1 therefore does not deploy the old XML policy bundle (`b0ed9246`),
including its privacy settings. The extension loader is not enterprise policy,
does not lock extensions on, and cannot enforce those privacy settings.

The extension list takes active L1 Firefox extensions as inspiration: Consent-O-Matic,
SponsorBlock, Enhancer for YouTube, TWP, Bitwarden, Violentmonkey, Refined GitHub,
Material Icons for GitHub, Tab Session Manager and Auto Tab
Discard, alongside uBlock Origin Lite. Store names and CRX update availability
were checked on December 7, 2026. This is not a runtime compatibility check or
an import of Firefox extension settings, scripts, credentials or sessions.

Firefox-specific tools (such as Tridactyl, Sidebery and WebHID for Firefox),
unverified/unavailable counterparts (including Web Search Navigator and Imagus),
and disabled Firefox add-ons are intentionally omitted. Aria2 Integration is
also omitted because M1 has no configured aria2 RPC endpoint. No unrelated
similarly named replacement is installed.

## Smart home apps

`device.nix` installs the Home Assistant companion from its GitHub release and
expects Mi Home from Google Play. After `android-rebuild switch`, run
`android-rebuild assist` to open the Mi Home listing. Then sign in to Home
Assistant at `http://192.168.2.3:8123` (LAN, or away from home through T1's
tailnet subnet route) and allow location to appear on its map.

## Release source updates

Run `android-sources-update` in the repo devshell and review the diff under
`hosts/android/_sources/` before committing. This updates Termux Launcher's
`nix-v*` arm64 APK and KernelSU modules with predictable release asset names. It
does not change install order, enablement, or anything on the phone. Modules
without predictable asset names still have explicit pins in [kernelsu/modules.nix](kernelsu/modules.nix).
AERA plugins, kernel images, recovery images, and OTAs are not tracked here.
If tag discovery returns HTTP 401, check the GitHub entry in `~/.netrc` or
pass `--keyfile` with a valid nvchecker GitHub token.

For a Termux URL change, also refresh the APK lock with
`nix run .#android-rebuild -- update --flake .#M1 --lock hosts/android/M1/apps.lock.json`.
The `m1-termux-source-lock` flake check compares the URL and SHA-256. Review the
signing certificate for changes before deploying. Review new KernelSU archives and run
`m1-ksu plan` separately before applying them.

## KernelSU (`kernelsu/`)

M1's planned declarative root-module management should target ReSukiSU/KernelSU,
not B1's Magisk wrapper. The shared module format, `/data/adb/modules` layout,
and disable/remove markers are compatible, but installation and activation are
not interchangeable. M1 should use `ksud module install` (or the manager-supported
equivalent exposed by the installed ReSukiSU build), while B1 continues to use
`magisk --install-module`.

`m1-ksu` implements this boundary. Modules are declared in [kernelsu/modules.nix](kernelsu/modules.nix) (URL,
sha256, optional `enable`/`order`), fetched into the Nix store by hash, and passed to
[ksu.py](https://github.com/DivitMittal/nix-android-extensions/blob/main/modules/kernelsu/ksu.py) as its manifest through the
`extensions.kernelsu` module. Run `nix run .#m1-ksu -- --serial SERIAL plan` (or `apply`).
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

### Tailscale (Shellscaled)

The ARM64 Shellscaled ZIP and its bundled daemon are pinned in `kernelsu/modules.nix`.
Use `m1-ksu --serial SERIAL --tailscale-only plan` and `apply` to reconcile only
this module and [`kernelsu/tailscale.nix`](kernelsu/tailscale.nix). If activation is
staged, reboot and apply again. Upgrade through the Nix pin, not the module UI.
Termux Launcher stays unprivileged and uses its existing proot environment.

Keep the official Android app installed for rollback, but disconnect its VPN
before enrolling the daemon. For one-time enrollment, run:

```sh
adb -s SERIAL shell "su -c '/data/adb/modules/shellscaled/bin/tailscale login --hostname=m1 --accept-routes=true --accept-dns=false'"
```

Open the URL it prints to authorize the new node, or supply a one-time auth key
from a private on-device file with `--auth-key=file:/path/to/key`. Never put the
key in Git or the Nix store. Run `m1-ksu --serial SERIAL --tailscale-only apply`
afterward to verify preferences. The module preserves the node identity in
`/data/adb/shellscaled/state` across upgrades; uninstall erases it.

Before retiring the official app, verify that a normal Android app can reach a
tailnet service by IP and full MagicDNS name, after a reboot and after switching
between Wi-Fi and cellular. Strict Private DNS or app-level encrypted DNS can
bypass the split resolver. To roll back, set `shellscaled.enable = false` in the
module declaration, apply and reboot, and reconnect the official app. Disabling
the module, unlike uninstalling it, preserves its node state.

### MultiRoute and its root dependencies

`routing/multiroute.nix` declares the manual Wi-Fi profile for Bilibili,
Weibo and WeChat. Use `nix run .#m1-multiroute -- --serial SERIAL plan`
then `apply` or `check`. This checks NeoZygisk, Vector, m1_exit, MultiRoute's
KernelSU grant and exact user-0 scope against the existing `m1-ksu` config.
Only MultiRoute needs root for these rules. Do not scope it to the client apps.
The reconciler refuses to replace unrelated scenario state. It does not
activate the profile. Confirm the selected interface has internet first.

### Per-app exits (m1_exit)

`kernelsu/exit/apps.nix` lists user-0 packages for `warp`, `proton` and
`mullvad`. A package may appear in one list only. Only listed packages enter
sing-box's per-package TUN (`m1exit`), so unlisted apps keep Android,
MultiRoute and Shellscaled routing unchanged. LAN, tailnet (`100.64.0.0/10`,
`fd7a:115c:a1e0::/48`) and link-local destinations are excluded from the TUN.
No Android VPN slot is used. TCP and UDP are both carried.

Nix pins the sing-box core and generates one config per set of providers.
WireGuard peers are kept out of Nix and Git in root-only
`/data/adb/m1-exit/<provider>.json` fragments. At boot the module starts only
providers that have both apps and a fragment, so an unprovisioned provider is
simply off. If sing-box stops, listed apps fall back to their normal route:
this is fail-open, not a kill switch. Profile DNS is ignored.

1. Get a WireGuard profile into a private (`chmod 600`) file:
   Proton: account.protonvpn.com, Downloads, WireGuard configuration.
   Mullvad: `nix run .#mullvad-wg` or the account page.
   WARP: `wgcf register` then `wgcf generate`, after reviewing the WARP terms.
2. `nix run .#m1-exit-provision -- --serial SERIAL --provider proton ./wg.conf`
   (or `warp`, `mullvad`).
3. Add packages to `kernelsu/exit/apps.nix`, then
   `nix run .#m1-ksu -- --serial SERIAL --only m1_exit apply` and reboot if staged.
4. Check `https://www.cloudflare.com/cdn-cgi/trace` in a listed app (`warp=on`
   for WARP, or the provider's IP) and in an unlisted one. Verify tailnet IPs and
   MagicDNS still work.

Avoid assigning the same app in MultiRoute: once in the TUN, its traffic
leaves through the provider and MultiRoute's interface choice no longer applies.
To pause and persist across reboot, run `adb -s SERIAL shell "su -c
'/system/bin/sh /data/adb/modules/m1_exit/service.sh stop'"`. Remove
`/data/adb/m1-exit/stop` as root and reboot to resume, or run `service.sh restart`.

#### Status and dashboard

- **KernelSU WebUI:** open m1_exit in the KernelSU manager. It shows whether
  sing-box and the `m1exit` TUN are up, which providers are provisioned, the
  package list per provider and the recent log. It can restart the core and open
  the dashboard. It only reads app lists, so `apps.nix` stays the source of truth.
- **Dashboard:** sing-box's Clash API listens on `127.0.0.1:9090` only, with an
  offline zashboard at `http://127.0.0.1:9090/ui`. Use it for live connections,
  per-app traffic and outbound status. The secret is generated on the phone into
  root-only `/data/adb/m1-exit/api.json` and never enters Nix or Git. The WebUI's
  **Open dashboard** button passes it along. Any local app that knows the secret
  can control sing-box, so delete `api.json` and restart to rotate it.

### OhMyKeymint health

`m1-ksu plan` and `apply` check that `/data/misc/keystore/omk/config.toml` has the
four `[crypto]` seeds as 32-byte hex strings and that the `keymint` daemon is running.
They exit 3 if a check fails. The fix is manual because new seeds make the existing
`data/keymaster.db` unreadable. Generate new seeds with `openssl rand -hex 32`. Move
`data/keymaster.db`, `data/keymint.dat` and `data/timestamp` aside. The module's
daemon loop then restarts by itself. Leave `vb_hash` out instead of setting it to `""`.
On 2026-12-06 a config migration had left all four seeds blank. The old files are in
`/data/adb/omk-backup/` on the phone.

### Root grants (KernelSU manager)

[kernelsu/root.nix](kernelsu/root.nix) lists the only apps allowed root in the KernelSU-Next
manager. `m1-ksu plan` shows grant/revoke drift and `m1-ksu apply` writes App
Profiles via `ksud profile set`, revoking root from every unlisted app.
`com.android.shell` is never touched so adb deploys keep working.

### zygisk-detach list

[kernelsu/zygisk-detach.nix](kernelsu/zygisk-detach.nix) is the exact set of apps hidden from Play
Store updates. `m1-ksu apply` serializes it with the module's own `detach`
binary into `/data/adb/zygisk-detach/detach.bin` and restarts Play Store.

## Keyboard (`keyboard/`)

With Unexpected Keyboard (`juloo.keyboard2`) installed and the ADB shell granted
root through KernelSU, run from the repository root:

```sh
nix run .#m1-keyboard -- --serial SERIAL plan
nix run .#m1-keyboard -- --serial SERIAL apply
```

`plan` is read-only and returns exit code 3 if changes are pending. `apply`
manages the standalone app's layout and makes it the default input method for Android's owner user. It
updates and checks both the settings screen's preferences and the live input
method's direct-boot preferences. It does not modify Termux Launcher's
embedded layout or disable M1's other input methods.

The layout itself lives in
[TLTR](https://github.com/DivitMittal/TLTR/tree/master/unexpected-keyboard): `tltr.xml` for this
app and `termux-launcher.xml` for the launcher's keyboard. To change one, push it to TLTR, run
`nix flake update TLTR` here, then apply. The app splits the layout itself in landscape.
`STYLE` in [keyboard.py](keyboard/keyboard.py) sets the flat black look and key height.

### Local voice typing

On L1 (Intel macOS), with the launcher API running on M1 and Unexpected Keyboard selected:

```sh
nix run .#m1-voice -- --serial SERIAL
```

This builds a standalone auxiliary IME, signs it on L1 and grants it microphone access.
If Whisper ACFT Base is missing, the launcher starts the catalog download. Rerun after it
finishes. Back up `$XDG_DATA_HOME/m1-voice` (default `~/.local/share/m1-voice`) privately:
Android requires the same signing key for upgrades. No model, API token or signing key
is stored in Git or baked into the APK. The IME receives a private copy of the launcher's
API token, which is not limited to speech. Rerun after rotating it or changing the port.

Swipe up on Enter, choose **M1 Local Voice** if prompted, tap **Record**, speak, then
**Stop**. Audio is capped at 30 seconds and uploaded only to the launcher's loopback
`/v1/audio/transcriptions` endpoint. **Cancel** discards a take. Password fields are
excluded. To check offline behavior, repeat in airplane mode in a blank note. If Android
filters the voice list, try selecting M1 Local Voice directly from the input picker.
Google voice typing remains available separately. To remove the bridge, switch back to
Unexpected Keyboard and run `adb -s SERIAL uninstall dev.divit.localvoice`. This leaves
Whisper installed for the launcher.

## Recovery (`recovery/`)

Edit [recovery/theme.nix](recovery/theme.nix) to set AERA's native preset, six-digit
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

### Plugins

[recovery/plugins.nix](recovery/plugins.nix) pins the approved SysInfo and Atkinson
Hyperlegible Next releases. Build with `nix build .#m1-aera-plugins`. With
storage unlocked in AERA, copy the two `.aerap` files into `Download/AERA-plugins`
and open each in AERA's package picker. Use **Install plugin**, not a partition
flash, and stop if either package is flagged unofficial. This nightly does not
support plugin installation by CLI. Select Atkinson in Theme Engine after install.

## Vector scopes (`vector/`)

`device.nix` and `apps.lock.json` pin WAEnhancer, InstaEclipse, and Telegami.
[vector/scopes.nix](vector/scopes.nix) declares each module's app scope; `m1-ksu apply`
enforces it through Vector's own CLI (`/data/adb/lspd/cli`): listed modules get exactly
that scope and are enabled (an empty list disables), unlisted modules are disabled. The
historical Android `system` scope is deliberately not restored. Telegami targets the official
Telegram direct-download app (`org.telegram.messenger.web`) on M1 instead of Cherrygram.
InxLocker, CleanShare and ONextBox use the framework scope. ONextBox also hooks
system apps on ColorOS 17 EX01. Review its scopes before changing ROMs.
After applying and rebooting, select InstallerX Revived in InxLocker. Eta and
ShizuCallRecorder are installed without enabling hooks or granting permissions.
Module-private settings are not managed.
The Nord's `Download/Backups` directory contains encrypted WhatsApp stickers
and payment backgrounds; it is not a second LSPosed scope export.

### Accessibility services

[accessibility/services.nix](accessibility/services.nix) lists the accessibility services
that stay on. MacroDroid's "keep accessibility services running" puts back its own saved
list whenever the setting changes, so a service enabled by hand goes off again.
`m1-accessibility` removes that saved list from MacroDroid's prefs (with MacroDroid
disabled, since a running copy writes it back) and writes the declared services. Add a
service to the file, not in Settings, and don't re-enable the keep-running option in
MacroDroid.

```sh
nix run .#m1-accessibility -- --serial SERIAL plan
nix run .#m1-accessibility -- --serial SERIAL apply
```

### Termux Launcher settings

[launcher/settings.nix](launcher/settings.nix) declares the launcher's UI settings (look, Dock,
drawer, terminal, X11), one attrset per SharedPreferences store. The app's only restore path is
the Import settings file picker, so `m1-launcher` merges the declared keys into the stores as
root, with the launcher disabled while it writes, then starts it again. Undeclared keys are left
alone. Applying closes open terminal sessions. Key names are internal to the app: after a
launcher upgrade, run `plan`, and re-seed from `dump` if settings moved.

```sh
nix run .#m1-launcher -- --serial SERIAL plan
nix run .#m1-launcher -- --serial SERIAL apply
nix run .#m1-launcher -- --serial SERIAL dump   # current phone settings as Nix
```

[launcher/folders.nix](launcher/folders.nix) declares app folders the same way, for apps this
config installs or configures only (`checks.m1-launcher-folders`). `apply` puts each declared
app in its folder and takes it out of the others. Other folders, apps added to a declared folder
by hand, and the order stay as they are on the phone. If a folder is left with one app, it goes,
as it does in the launcher. The declared dock apps are added when missing.

The Linux folder holds the drawer's "Linux apps" from [M1's nix-on-droid](../../droid/M1). They have
no Android package, so they are written by desktop file id, as in `x11:linux/session:openbox`.

```sh
nix run .#m1-launcher -- --serial SERIAL dump-pinned > pinned.json   # back up folders and dock
```

### NFC host cards (MacroDroid + nix-on-droid)

MacroDroid only supplies the NFC trigger. The logic is `m1-nfc` (`nfc/m1-nfc.sh`), installed into
M1's nix-on-droid by `hosts/droid/M1/nfc.nix`, which also sets `allow-external-apps = true`.
The tag's text must be a bare host ID such as `T3`: uppercase letters, digits, `_` or `-`, at most
32 characters, and listed in `nfc/hosts.json` (baked into the store, checked against
`extensions.rexpocket.hosts`). Otherwise the scan is ignored. The card
`/storage/emulated/0/Sync/HostCards/<ID>.txt` is printed as plain text (control characters stripped,
capped at 4 KB) and RexPocket only opens if you answer `y`. Nothing on the tag or in the card is run.
Tests: `bash hosts/android/M1/nfc/test.sh hosts/android/M1/nfc/m1-nfc.sh` (also `checks.m1-nfc`).

One-time MacroDroid macro (by hand, never changes when hosts do). MacroDroid only declares stock
Termux's `com.termux.permission.RUN_COMMAND`, so it can't be granted the launcher's; it sends the
intent through root instead (granted in `kernelsu/root.nix`):

- Trigger: NFC Tag, any tag. Write plain NDEF text `T2`/`T3` onto stickers.
- Action: Shell Script, run as root:

      am startservice --user 0 -n com.termux.launcher.nix/com.termux.app.RunCommandService \
        -a com.termux.launcher.nix.RUN_COMMAND \
        --es com.termux.launcher.nix.RUN_COMMAND_PATH /data/data/com.termux.launcher.nix/files/usr/bin/login \
        --esa com.termux.launcher.nix.RUN_COMMAND_ARGUMENTS m1-nfc,{nfc_tag_text} \
        --ez com.termux.launcher.nix.RUN_COMMAND_BACKGROUND false

  Replace `{nfc_tag_text}` with MacroDroid's tag-text magic text. Its only effect is to be passed to
  `m1-nfc` as one argument, which rejects anything but an allowlisted ID. Action and extras use the
  launcher's package name; the stock `com.termux.RUN_COMMAND` is rejected.

Cards are published to `~/Sync/HostCards/` on L1 by `deploy-host T2|T3` and by `hts`/`hms`
(L1.txt), and reach M1 through Syncthing. Deploy the script with M1's nix-on-droid switch.
