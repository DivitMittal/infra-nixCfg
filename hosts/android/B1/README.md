# B1 — Boox C69 HD (16 GB)

Controller-side Android management through nix-android, alongside M1 and E1.
This profile is on `feat/boox-c69`, based on `feat/nix-android-device` (PR #40).
The owner confirms the C69_M_STAR Android 11 firmware documented by the
community, for AI conversations, EPUBs, research papers and RSS. B1 is declared
as ARM64. The received reader matches the model, ABI, firmware fingerprint,
kernel and SDK in `identity.json`. The manifest sets a five-minute screen timeout
and the front-button mapping, manages the reading apps, and disables selected
packages.

## Layout

```
B1/
├── device.nix, apps.nix    # nix-android: settings, apps, debloat import
├── apps.lock.json          # APK lock for apps.nix
├── identity.json           # pinned device identity, kernel/SDK, TWRP image
├── controller/             # b1-device: inspect/audit/plan/apply (+ inspect.sh)
├── debloat/                # reviewed disable candidates (catalog.nix, debloat.nix)
├── magisk/                 # b1-magisk: modules (magisk.nix) + boot media build
├── keyboard/               # b1-keyboard: Unexpected Keyboard TLTR layout + IME
└── koreader/               # b1-koreader: KOReader config payload + deploy
```

Retired entries stay in their file as comments so they can be restored.

## First connection

A USB data cable and authorization on the reader are required. Enable debugging
through its app-management or developer settings, depending on the firmware.
If `adb devices -l` shows `unauthorized`, unlock B1 and accept the USB debugging
prompt on B1. This is separate from Windows administrator privileges. If the
prompt is missing, unplug and reconnect the unlocked reader. If needed, revoke
USB debugging authorizations on B1 and reconnect (this forgets other controllers).

### Read-only USB audit on Windows or WSL

Install Android SDK Platform-Tools and Python 3 on Windows, or use Python 3 in
WSL and call the Windows `adb.exe` there. Windows owns the USB connection; the
WSL route does not require passing the USB device through to Linux. Use the
same Windows `adb.exe` that listed the reader and its exact serial:

```powershell
& 'C:\path\to\platform-tools\adb.exe' devices -l
python hosts/android/B1/controller/controller.py --adb 'C:\path\to\platform-tools\adb.exe' --serial SERIAL audit
```

```sh
python3 hosts/android/B1/controller/controller.py --adb /mnt/c/path/to/platform-tools/adb.exe --serial SERIAL audit
```

The audit verifies firmware identity and reads the timeout, button settings,
default IME, pinned app versions and ChatGPT presence for user 0. It does not
write to the reader, read app data, or require root or Nix. A successful audit
means it collected state, not that the state matches the desired profile.
Use the Nix controller below for the actual convergence plan. On WSL, use
`nix build path:.#b1-koreader --no-link` if Nix cannot resolve the Windows path
in a Git worktree's `.git` file.

The TLTR and Magisk plans can also use the same Windows ADB client from WSL,
with existing Shell superuser permission on B1:

```sh
nix run path:.#b1-keyboard -- --adb /mnt/c/path/to/platform-tools/adb.exe --serial SERIAL plan
nix run path:.#b1-magisk -- --adb /mnt/c/path/to/platform-tools/adb.exe --serial SERIAL plan
```

For Magisk `apply`, use an ADB client that can read the Nix-built ZIP's local
path. The Windows client above is sufficient for `plan`, which transfers nothing.

### Full inventory on a Nix controller

Run from this worktree's root:

```sh
nix develop
adb devices
bash hosts/android/B1/controller/inspect.sh SERIAL
```

Use the reader's serial explicitly; M1 or E1 might also be connected. The script
reads selected properties, screen size and package inventories. Snapshots stay
outside Git in `${XDG_STATE_HOME:-$HOME/.local/state}/infra-nixCfg/B1/`, with
private file permissions. It does not install, disable, remove or reboot anything.
An interrupted snapshot is incomplete; rerun the command if it fails.

## Verify, plan and apply

Use the B1 controller from this repository root:

```sh
nix run .#b1-device -- --serial SERIAL inspect
nix run .#b1-device -- --serial SERIAL plan
# After reviewing the plan:
nix run .#b1-device -- --serial SERIAL apply
```

`inspect` only reads the selected reader. All modes verify the expected model,
SDK 30, ARM64 ABI, Bengal platform, exact firmware fingerprint and kernel prefix.
A mismatch stops before nix-android or a settings write. Inspect reports the
boot lock state and slot without assuming a missing slot means `_a`.
Use `--flake /path/to/this/checkout` if running outside the repository root.

The default settings retain **Back** on a short front-button press and use
**Recent Apps** on a long press, replacing the nonfunctional frontlight action
on this hardware. The screen timeout is **five minutes**, and the global
side-key short-press customization toggle is set to `0`. Display density, radio
settings and Google services are not managed; the separate keyboard tool below
manages the IME.

`plan` uses nix-android's read-only plan and preserves exit 3 for pending changes.
`apply` saves original values of every managed setting outside Git with private
permissions, runs nix-android, and sends `onyx.action.refresh_keymapping` only
when the switch succeeds. The reload runs even when the manifest already matches,
so retrying apply can recover from an interrupted reload. Prefer this wrapper to
calling `android-rebuild switch` directly, which does not send the Onyx reload.
ADB readback confirms stored values, not what the hardware does. On the reader,
verify a short press goes Back, a long press opens Recents, and the screen
sleeps at the configured timeout. Open a text field to check TLTR input and open
an EPUB and PDF in KOReader to check rendering and the installed plugin menus.

Original values are in
`${XDG_STATE_HOME:-$HOME/.local/state}/infra-nixCfg/B1/before-apply-*/settings.json`.
Keep the **first** snapshot: later snapshots can contain already-managed values.
For recovery, restore the recorded namespace/key/value with Android `settings
put`; a recorded `"null"` represents an unset key and requires `settings delete`
instead. Reload the key mapping after restoring its settings. Reverting Git
alone does not restore Android state. Snapshots include the selected serial and
firmware identity and must remain outside the public repository.

## Recovery artifact and root research

`nix build .#b1-recovery --no-link --print-out-paths` obtains the TWRP image from
[Zeusx212 Power Studio v1.1.4](https://github.com/Zeusx212/onyx-c69hd-power-studio/releases/tag/v1.1.4),
verified against its pinned SHA-256 in `identity.json`. It only downloads an image;
it never reboots, unlocks, boots recovery or flashes a partition. The byte hash
identifies the upstream artifact, not a compatibility test on our unit.

The [recovery fork](https://github.com/Zeusx212/android_device_onyx_c69) reports
working e-ink/touch and root ADB, but still uses the stock prebuilt 4.19.157 kernel.
It provides a useful route to investigate our own partition backups after device
verification. It does not provide matching kernel source or a ReSukiSU/SUSFS
build. Do not substitute shared pre-patched boot images for our own stock images.
B1 booted the pinned TWRP image in RAM and we verified read access to both
slots' stock boot, vbmeta and recovery partitions. The backups stay outside
Git. Magisk 31.1 was patched on B1 from its own stock boot image, tested in RAM
and flashed to `boot_a`. TWRP was then flashed to `recovery_a`, booted from
that partition, and verified by readback. B1 retains stock recovery on slot B.
Before any recovery write, verify the serial, read
`is-userspace` and `current-slot` in Fastboot, and check the stock backups.
Use the explicit recovery partition for the selected slot. Restore that
slot's original recovery image to undo the change.

### Slot B fallback and OTA

B1 runs rooted from slot `_a`. Slot `_b` keeps stock boot and stock recovery
as an untouched fallback; `fastboot set_active b` boots unrooted firmware.
Stock images of both slots are in `~/Downloads/B1-backups/stock-partitions/`
(with `SHA256SUMS`), alongside `B1-stock-boot-a.img` and the Magisk-patched
image, which were moved off `/sdcard/Download` after hash verification.

Before accepting a Boox OTA: the OTA writes the inactive slot `_b` and switches
to it, which drops root and TWRP. Afterwards, patch the new slot's boot image
with Magisk again, flash it to that slot, and rerun `b1-magisk apply`. The OTA
service stays enabled (it is in `debloat/catalog.nix`'s protected list).

### Magisk modules

Declare module IDs, pinned archives, and the desired enabled state in
[magisk/magisk.nix](magisk/magisk.nix). Use a Nix-built ZIP or a hash-pinned download matching the ID
in `module.prop`. Grant **Shell** superuser access in Magisk for the CLI.

```sh
nix run .#b1-magisk -- --serial SERIAL plan
nix run .#b1-magisk -- --serial SERIAL apply
```

`b1-magisk` is nix-android-extensions' `extensions.magisk` reconciler, set up
in [extensions.nix](extensions.nix). It checks `identity.json`'s
`expectedProperties` before reading anything as root. Planning is read-only
and returns 3 when actions are pending. Apply stages changed archives through
`magisk --install-module` and sets the enabled state with Magisk's `disable`
flag. It records each archive's SHA-256 under `/data/adb/infra-nixcfg` after a
successful install, so it can track provenance even when an upstream installer
transforms the ZIP contents; receipts the earlier B1 tool left inside a module
are still read. An existing UI install is adopted by reinstalling it once.
Reboot explicitly to activate changes. Removing an entry leaves it unmanaged.
Set `enable = false` and apply to disable it, or `absent = true` to uninstall.

The `b1-media` output builds the first managed module, which supplies
standby and shutdown art and an uncompressed boot animation. Edit
[magisk/media/build.py](magisk/media/build.py) to customize the artwork. To use the 758 × 1024 image
without the overlay, copy `B1-standby.png` from the same output into
`/sdcard/Pictures/Screensaver/` and select it in BOOX's screensaver settings.

The front-button mapping follows
[Zeusx212's native Onyx setting interface](https://github.com/Zeusx212/onyx-c69hd-button-remap).
The broad RAM/debloat presets, root wake daemon, and GUI flashing fallbacks are
not dependencies of this profile. No external desktop utility is executed.

### Keyboard

[Unexpected Keyboard](https://github.com/Julow/Unexpected-Keyboard)
(`juloo.keyboard2`, declared in `apps.nix`) replaces Onyx's bundled keyboards.
The shared [`keyboard/layout.xml`](https://github.com/DivitMittal/nix-android-extensions/blob/main/modules/keyboard/layout.xml) in nix-android-extensions is the
[TLTR](https://github.com/DivitMittal/TLTR) QWERTY layout. Run the CLI with
B1 switched to its Android owner user (user 0), and grant **Shell** superuser
access in Magisk.

```sh
nix run .#b1-keyboard -- --serial SERIAL plan
nix run .#b1-keyboard -- --serial SERIAL apply
```

Unexpected Keyboard 2.2.1 stores the `layouts` preference in two places:
the settings screen uses credential-protected storage under `/data/user/0`,
while the running keyboard reads device-protected storage under `/data/user_de/0`.
`apply` stops the app before reconciling both copies, restores their ownership
and SELinux context, then enables and
sets Unexpected Keyboard as the default IME, retrying `ime set` a few times
to ride out `InputMethodManagerService`'s enabled-method cache catching up
with a just-issued `ime enable`. Only after verifying that Unexpected
Keyboard is enabled and default for user 0 does `apply` run
`pm disable-user --user 0` on any enabled `com.onyx.kime` or
`com.onyx.latinime` packages. Missing or already disabled packages are skipped.
This retains the APKs and app data and does not change other users' package
state. `plan` is read-only and exits with status 3 if either the shared
keyboard configuration or the stock package state needs changes.

The shared layout is a close relative of
`hosts/droid/M1/keyboard/layout.xml` (Termux Launcher's embedded keyboard on
M1), not the same file: the M1 variant's space-key diagonal swipes call
Termux Launcher's own window/session-switching commands (`tool:...`), which
the standalone Unexpected Keyboard app would type as literal text instead of
running. This copy drops those five swipes and keeps everything else
identical. Update both files together when the shared TLTR design changes.

To recover a bundled keyboard, re-enable the package that exists on your
firmware, then find its component ID and enable/select it for user 0:

```sh
adb -s SERIAL shell pm enable --user 0 com.onyx.kime       # if installed
adb -s SERIAL shell pm enable --user 0 com.onyx.latinime   # if installed
adb -s SERIAL shell ime list -a -s --user 0
adb -s SERIAL shell ime enable --user 0 STOCK_IME_ID
adb -s SERIAL shell ime set --user 0 STOCK_IME_ID
```

Replace `STOCK_IME_ID` with the full component ID from the list. The next
`b1-keyboard apply` will switch back to Unexpected Keyboard and disable the
stock packages again.

## Select debloat entries

The reference is [RodrickRK/boox-debloat](https://github.com/RodrickRK/boox-debloat),
specifically `apps.json` at revision
`e045a46d0d694f94814838aac1a33b7e601e7382`. It targets **C69_M_STAR education
firmware**, not every C69 HD. [debloat/catalog.nix](debloat/catalog.nix) records its candidates and protected
packages. The B1 manifest selects printing, print recommendations, the Android
Easter egg, the education app, Onyx Mail, NFC and the two Onyx diagnostic apps.

After checking the package is present and unnecessary on this device, start with
one entry in `device.nix`, for example:

```nix
boox.disabledPackages = ["com.android.egg"];
```

This profile uses `pm disable-user --user 0` rather than the upstream tool's
user-level uninstall. It retains APKs and app data. The module restricts both
`boox.disabledPackages` and direct `android.packages.disabled` declarations to
the candidate catalog. It excludes the Onyx launcher, ksync, screen manager,
gallery, media providers, OTA and Google components. It does not repair any
of these if a previous tool already removed or disabled them.

```sh
nix run .#b1-device -- --serial SERIAL plan
# After reviewing the exact changes:
nix run .#b1-device -- --serial SERIAL apply
nix run .#b1-device -- --serial SERIAL plan
```

Check reading, sleep/wake, setting a sleep picture, Wi-Fi and USB after each
small batch and after a reboot. Missing candidates are skipped by the engine;
that does not establish firmware compatibility. Keep `apps.cleanup = "none"`:
an incomplete manifest must not uninstall existing third-party apps.

## Restore a disabled package

Remove the package from `boox.disabledPackages` first, then explicitly enable it:

```sh
adb -s SERIAL shell pm enable --user 0 com.android.egg
adb -s SERIAL shell pm list packages -e
nix run .#b1-device -- --serial SERIAL plan
```

Removing the declaration or reverting Git does **not** undo a disable. Android
convergence is not an atomic NixOS rollback. The inventory snapshot records which
packages were already disabled, so only undo changes made during this setup.
This profile does not uninstall system apps; restoring apps removed by other
tools requires a separate, firmware-compatible procedure.

## Reading apps and library

The `apps.nix` module pins KOReader, inkOS, Aurora Store and Obtainium from
their upstream releases and EinkBro and Feeder from F-Droid.

| Use                               | App      | Workflow                                                              |
| --------------------------------- | -------- | --------------------------------------------------------------------- |
| EPUBs                             | KOReader | Local books; OPDS for a hosted library later                          |
| Research papers                   | KOReader | PDF margin crop, zoom or reflow; retain the original PDF              |
| AI conversations and web articles | EinkBro  | Default browser (set by `b1-device apply`); bookmark the AI service   |
| Android home screen               | inkOS    | Default Home app (set by `b1-device apply`)                           |
| RSS                               | Feeder   | Offline articles and OPML subscriptions; independent local feed state |

Default-app roles live in `extensions.nix` (`roles`), the B1 equivalent of
M1's `android.defaultApps`. Android 11 has no `cmd role get-role-holders`, which
nix-android needs, so `b1-device` reads `dumpsys role`, reports drift in `plan`
and runs `cmd role add-role-holder` in `apply`. The Onyx launcher stays enabled.

ChatGPT is an attended package. On a fresh B1, verify the device with
`b1-device inspect` and review the plan before installing the pinned APKs.

```sh
nix run .#android-rebuild -- bootstrap --flake .#B1 --serial SERIAL
```

Bootstrap pauses while ChatGPT is missing. Install OpenAI's ChatGPT through
Aurora Store, then rerun the B1 plan and apply.

[KOReader](https://github.com/koreader/koreader) supports EPUB/PDF and e-ink
reading. [EinkBro](https://github.com/plateaukao/einkbro) avoids unnecessary UI
animations; its current source requires SDK 24. [Feeder](https://github.com/spacecowboy/Feeder)
requires SDK 29 in current source, within Android 11's SDK 30, and supports
offline reading and OPML import/export. It does not synchronize read state with
an RSS server. For an existing server, first try its web UI in EinkBro, then
choose a compatible native client if needed.

This repository already declares RSSHub on T3 at `http://T3.lan:31200`
(`hosts/nixos/T3/rsshub.nix`). Add the desired RSSHub route URLs as Feeder
subscriptions while on the home LAN; the base URL alone is not a feed. RSSHub
generates feeds and Feeder holds subscriptions/read state. Check that the
service is deployed and reachable before adding it. Desktop Calibre is also
configured in `home/gui/docs.nix`; use it as the main EPUB library. No Calibre
OPDS server is declared by this change.

The device imports `apps.nix` and resolves APKs from `apps.lock.json`. KOReader uses
`org.koreader.launcher`: the F-Droid flavor (`org.koreader.launcher.fdroid`)
disables user patches. See [the KOReader setup](koreader/README.md) for the
pinned plugins, Lua profiles and their deployment:

```sh
nix run .#android-rebuild -- update --flake .#B1 --lock hosts/android/B1/apps.lock.json
git diff -- hosts/android/B1/device.nix hosts/android/B1/apps.lock.json
nix run .#b1-device -- --serial SERIAL plan
```

The explicit `--lock` matters in this multi-device repository. Review SDK
compatibility separately: the lock resolver's ABI selection is not a substitute
for inspecting the chosen APK's minimum SDK. App pins are minimum versions;
nix-android does not downgrade newer installed versions.

For the first books, use USB file transfer or an explicit `adb -s SERIAL push`
to a chosen reader folder. Keep the main library on the computer; the 16 GB
listing is storage, not a reason to assume RAM or install a large background
sync stack. Add sync after confirming the workflow and battery behavior.

Keep firmware-specific e-ink refresh settings, sleep timing and front-light
controls in the Boox UI until their supported interfaces are verified. Preserve
the stock launcher and sleep-screen components. This setup does not install
nix-on-droid or Termux Launcher: whether those fit depends on the actual ABI,
Android version and intended use.

For AI, start with browser login to the preferred hosted service. Test typing,
scrolling and long replies on the reader before choosing a native client. The
manifest manages app installation, not browser sessions or service credentials.
Keep API keys and login data outside Git. Maintain the Android WebView through
the device's supported updater; a modern browser app still depends on its web
engine. Hosted AI chat performance on this exact firmware is unverified.

Start with a light theme, large text, paged movement and reduced animation in
each app where available. Try PDF cropping/landscape for papers; a small screen
can still make two-column papers awkward. Export feed subscriptions as OPML and
keep the non-secret subscription list with the configuration once selected;
feed import remains manual; KOReader preferences are managed by its separate bundle.

## KOReader customizations

See [koreader/README.md](koreader/README.md) for the managed Lua configuration,
KOAssistant research prompts, Markdown export, reading profiles and deployment.
