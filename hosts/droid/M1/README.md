# M1 nix-on-droid (Termux Launcher, Nix edition)

`com.termux.launcher.nix` runs nix-on-droid inside proot as Android uid 10062
(`M1.nix` pins it; re-read with `adb shell pm list packages -U | grep launcher.nix`
after any reinstall). nix-android installs the launcher (`hosts/android/M1/device.nix`).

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

From adb, run commands inside the environment as the app user, e.g.
`adb shell "su -c 'su 10062 -c \"/data/data/com.termux.launcher.nix/files/usr/bin/login x\" < script.sh'"`
(any argument makes login-inner run the command instead of the interactive shell;
the script is read from stdin).
