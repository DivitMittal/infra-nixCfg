# nix-android device module for the M1 phone (same physical device as the
# nix-on-droid host at hosts/droid/M1/M1.nix — this manages Android/adb-level
# state instead of the Termux/proot environment). See docs/OPTIONS.md at
# github:devindudeman/nix-android for the full option surface.
{
  device.name = "M1";
  # OnePlus 15R (CPH2767, Snapdragon 8 Gen 5), replacing the Nord 2 (DN2103)
  # in 2026-12. Read from the phone (CPH2767IN / OP612DL1, Android 16,
  # CPH2767_16.0.1.302(EX01), kernel 6.12 GKI) on 2026-12-05.
  device.abi = "arm64-v8a";

  apps.fdroid.packages = [
    "org.fdroid.fdroid"
  ];
  # The Nix environment is Termux Launcher's Nix edition
  # (com.termux.launcher.nix, from PickleHik3/termux-launcher's `-nix`
  # releases), configured by hosts/droid/M1 (#70). Stock com.termux is not used.

  # First Obtainium-tracked app to migrate off Obtainium itself — nix-android's
  # own bench config uses this exact source as its worked example.
  # The installed build is the GitHub one (dev.imranr.obtainium), not the
  # F-Droid flavour.
  apps.release."dev.imranr.obtainium".github = "ImranR98/Obtainium";

  # Android client for the Rex terminal multiplexer (GitHub release APK).
  apps.release."me.leaver.rexpocket".github = "leizhiyuan/rexpocket";

  # Termux Launcher, Nix edition: the home for hosts/droid/M1's nix-on-droid.
  # Not `.github`: the repo's "latest" release is the plain-Termux (com.termux)
  # flavour, so pin the `nix-*` tag's asset directly. Bump the tag to update.
  apps.release."com.termux.launcher.nix".url = "https://github.com/PickleHik3/termux-launcher/releases/download/nix-v1.3.0/termux-app_v1.3.0_nix_nix_arm64-v8a.apk";
}
