# M1 KOReader: reading, research, and RSVP

M1 uses the same pinned, checksummed deployment process as B1. It keeps
KOAssistant's five selected-passage actions, Markdown highlight exports,
vocabulary with context, original/reflow PDF profiles, and manual OPDS/RSS
workflows. It does not install ZenOS or apply B1's typography and paged-reading
defaults. The APK remains managed by `device.nix` and `apps.lock.json`.

## RSVP with FastReader

Open an EPUB with selectable text, then choose **More Tools → FastReader →
Start/Stop RSVP**. The initial settings are 300 words per minute, one word at a
time, and focus-point alignment. Tap the RSVP widget to stop. Start/stop can
also be assigned to a gesture via the `RSVP Reading` action. Tap-to-launch is
off initially so normal reading taps still work. Later changes in FastReader's
menu are retained in `settings/fastreader.lua`. Try an EPUB first; an image-only
PDF has no text for the plugin to display.

KOAssistant streams replies by default on M1. Configure a provider, model, and
credentials in KOAssistant's on-device settings. The selected passage and book
metadata are sent only when you invoke an action. Whole-book extraction,
library scanning, and web search are off by default. Never put provider keys
in Nix or Git.

## Deploy and verify

On the phone, open the official GitHub KOReader app, grant storage access, then
exit through KOReader's menu. The deployer requires an initialized
`/sdcard/koreader/settings.reader.lua` and will not force-stop the app. Run from
the repository root and use M1's serial from `adb devices -l`:

```sh
nix build .#m1-koreader --no-link
python3 modules/hosts/android/koreader/deploy.py --host M1 --serial SERIAL
python3 modules/hosts/android/koreader/deploy.py --host M1 --serial SERIAL --apply
python3 modules/hosts/android/koreader/deploy.py --host M1 --serial SERIAL --verify
```

The first deployer invocation is read-only. `--apply` verifies the staged files
before replacing the two managed plugin directories and the config files.
Backups stay under `koreader/.m1-backups/`; books, annotations, other plugins,
and device-local plugin preferences are not replaced. The startup patch owns
the settings and profile names listed in `payload/settings/m1.lua`; it only
seeds missing FastReader preferences. `--verify` checks installed file hashes,
not the reader UI.

To recover from startup problems, close KOReader and move
`patches/2-m1-reading.lua` out of `patches/`. Restore managed plugin directories
and backed-up settings as needed. Restoring old settings can revert later
changes, so keep the newest copies before restoring anything.
