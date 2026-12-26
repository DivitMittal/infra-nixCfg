# M1 nix-on-droid (Termux Launcher, Nix edition)

`com.termux.launcher.nix` runs nix-on-droid inside proot as Android uid 10062
(`M1.nix` pins it; re-read with `adb shell pm list packages -U | grep launcher.nix`
after any reinstall). nix-android installs the launcher (`hosts/android/M1/device.nix`).

## Linux apps and launcher settings

`launcher.toolkits.gui` installs swayimg, fonts, the X keyboard data and Openbox into the
nix-on-droid profile. Tap **swayimg** under **Linux apps** to browse `~/Pictures` and the
phone's own Pictures folder, or run `swayimg FILE` from a new shell.

`linux_display_backend = "wayland"` in `hosts/android/M1/launcher/settings.nix` (applied with
`m1-launcher`; in the app, **Settings → Workspace → Linux apps → Linux apps open in: Windows**)
gives each app its own window. swayimg needs it: it has no X11 mode. **Display** in the same
drawer list is the bare X11 desktop, which is black until an app opens on it.

Try another app without installing it: `nix run nixpkgs#zathura -- FILE`. What works:

- It must speak Wayland. There is no Xwayland on this edition, so X11-only apps need
  **Display** and `linux_display_backend = "x11"`.
- It must be able to draw in software. No OpenGL driver is installed; an app that insists
  on one (imv) exits at once.
- Its `.desktop` file must not say `NoDisplay=true`, or the drawer skips it. Add an entry
  to `xdg.desktopEntries` in `common/hosts/droid-launcher/_home.nix` if it does.

M1's TLTR layout also opens Display with an upper-right swipe on Enter. Run
`termux-reload-settings` after changing that layout.

If the launcher starts before the first Nix profile exists, it leaves a `termux-x11` script
pointing at a nonexistent `$PREFIX/bin/bash`. GUI activation clears that cache so the
launcher rebuilds it with `/system/bin/sh`. No separate Termux:X11 APK, distro, or `pkg`
install is needed.

## Deploy

Building on the phone fails: under proot, coreutils >= 9.11 `cp` cannot copy
read-only store sources ("setting permissions for 'source': No such file or
directory"), so `unpackPhase` breaks for derivations like `termux-am`. Build on
T2 (x86_64, aarch64 via binfmt) and copy the closure instead:

```sh
# 1. On T2, from a checkout of this repo (secrets input overridden with a local copy):
nix build --impure .#nixOnDroidConfigurations.M1.activationPackage \
  --override-input infra-nixCfg-secrets path:/path/to/infra-nixCfg-secrets
# The fork pins a prebuilt proot (`proot-termux-static-...-launcher`) no cache
# serves; first time only, `nix-store --export` it from the phone and import on T2.

# 2. Ship only what the phone lacks (`nix-store --export` on T2, then on the phone
#    inside the launcher: `nix-store --import`).

# 3. Activate on the phone (TMPDIR=/tmp: Android's /data/local/tmp is not writable):
TMPDIR=/tmp $GEN/activate
nix-env -p /nix/var/nix/profiles/per-user/nix-on-droid/nix-on-droid --set $GEN
```

## SELinux labels (sessions close instantly otherwise)

Anything written into the app's data as root (the `nix-store --import` above when
run via `su`, `adb push` + `cp`) gets `app_data_file:s0` without the app's MLS
categories. The app (`untrusted_app_27`, `s0:c62,c256,c512,c768`) then cannot see
those store paths, proot reports `usr/bin/sh not found`, and every new terminal
session exits at once. `adb`'s `su 10062` is not confined the same way, so tests
from adb still pass. After any root-side copy, relabel:

```sh
adb shell "su -c 'chcon -hR u:object_r:app_data_file:s0:c62,c256,c512,c768 \
  /data/data/com.termux.launcher.nix/files'"
```

(`restorecon` does not apply the per-app categories; read them with
`ls -Z /data/data/com.termux.launcher.nix`. Toybox `find -context` skips
symlinks, so don't filter with it: `usr/bin/sh` is a symlink and was the blocker.)

Verify as the app itself (plain `su 10062` is not confined, so it hides this):

```sh
adb shell "su -c 'su 10062 -Z u:r:untrusted_app_27:s0:c62,c256,c512,c768 -c \
  \"/data/data/com.termux.launcher.nix/files/usr/bin/login sh -c \\\"echo OK\\\"\"'"
```

From adb, run commands inside the environment as the app user, e.g.
`adb shell "su -c 'su 10062 -c \"/data/data/com.termux.launcher.nix/files/usr/bin/login x\" < script.sh'"`
(any argument makes login-inner run the command instead of the interactive shell;
the script is read from stdin).

## Apps on T2

`on-t2 APP [ARG...]` runs a Linux app on T2 and opens its window in the launcher, through
[waypipe](https://gitlab.freedesktop.org/mstoeckl/waypipe) over SSH. It runs what T2's own home
already installs, with the same config, and paths are T2's: `on-t2 sioyek --new-instance papers/x.pdf`.
Drawer entries are in `hosts/droid/M1/on-t2.nix`.

- **Needs:** T2 up and reachable (LAN, or the tailnet through T1), Termux Launcher
  2.0.0-pre.13 or **Linux apps open in: Windows**, and the fleet key at
  `~/.ssh/agenix/id_ed25519` inside the launcher.
- **App already open on T2:** plain `sioyek` hands the file to the copy that is running, so
  nothing opens here; pass `--new-instance`. Firefox can't open the same profile twice, so
  close it on T2 first.
- **Link drops:** the app carries on after a short gap. After two minutes it closes, and what
  it hadn't saved is lost. T2 can keep running an app that sat idle through the drop, for up to
  about two hours.
- **Drawer entry does nothing:** run the same `on-t2` command in a shell to see SSH's error.
- **No sound and no X11 apps.** OpenGL apps are drawn by T2's CPU: its GPU would need a
  driver on M1 as well.
