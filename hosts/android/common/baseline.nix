# Baseline apps for every Android phone (nix-android). Imported by each phone's
# device.nix; host-specific apps stay in that host's device.nix.
# Sources, in order of preference:
#   - apps.fdroid.*  : F-Droid (main repo or a named repo with a pinned signing fingerprint)
#   - apps.release.* : vendor/GitHub release APKs, signer recorded in apps.lock.json
#   - apps.play      : Play Store apps; asserted present, installed by hand via `android-rebuild assist`
# Run `android-rebuild update --flake .#HOST` after editing to refresh that host's lock.
{
  apps.fdroid.packages = [
    "org.fdroid.fdroid"
    "com.aurora.store"
    "com.github.catfriend1.syncthingfork"
    # "org.localsend.localsend_app" # replaced by croc
    "juloo.keyboard2"
    "org.fossify.filemanager"
    "org.fossify.gallery"
    "net.mullvad.mullvadvpn"
    "com.tailscale.ipn"
    "io.element.android.x"
    "chat.simplex.app"
  ];

  # Guardian Project's own repo; fingerprint read from its entry.jar signer on 2026-12-05
  # and matches the one published at guardianproject.info/fdroid.
  apps.fdroid.repos.guardianproject = {
    url = "https://guardianproject.info/fdroid/repo";
    fingerprint = "b7c2eefd8dac7806af67dfcd92eb18126bc08312a7f2d6f3862e46013c7a6135";
    packages = ["org.torproject.android"];
  };

  apps.release = {
    "dev.imranr.obtainium".github = "ImranR98/Obtainium";
    "com.x8bit.bitwarden".github = "bitwarden/android";
    "moe.shizuku.privileged.api".github = "RikkaApps/Shizuku";
  };

  apps.play = [
    "com.whatsapp"
    "com.google.android.apps.photos"
    "com.google.android.apps.nbu.paisa.user"
    "com.phonepe.app"
  ];
}
