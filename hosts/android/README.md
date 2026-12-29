# Android deployment

From the repository root on the device's controller, use `adb devices` to
select the serial. Plan is the default. Replace `plan` with `apply` to write.

```sh
nix run .#m1-deploy -- plan --serial SERIAL
nix run .#b1-deploy -- plan --serial SERIAL
nix run .#e1-deploy -- plan --serial SERIAL
```

- M1: Android settings and packages, KernelSU, keyboard, accessibility,
  Aera theme, Syncthing, RexPocket, EnforceDoze, Vector, Titanium verification
  (plan in preview), NexFusion, Morphe cleanup and KOReader verification.
  Add `--with-sounds` after provisioning the private `playing-god.flac`
  required by `m1-sounds`.
- B1: device manifest, Magisk, keyboard, Syncthing and KOReader verification.
- E1: Android settings and packages. Run from T2.

Apply pairs Syncthing with local L1 on M1 and B1. Run those from L1.
Recovery, credentials, launcher restarts and KOReader replacement remain
separate domain commands. No automatic reboot or rollback. Exit 3 is reported
at the end for pending steps. Other failures stop the sequence immediately.
