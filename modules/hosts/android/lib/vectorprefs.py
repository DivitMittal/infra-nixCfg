"""Merge declared settings into a Vector module's preferences over adb + root.

WaEnhancer and InstaEclipse keep their switches in one SharedPreferences file.
Telgami does not: its hooks read a LibXposed remote store named "features",
which Vector keeps as Java-serialized rows in its module database. Either way
declared keys are merged. Keys the app wrote and this manifest does not mention
are kept, and dropping a key here does not turn it off on the phone.
"""

import argparse
import json
from pathlib import Path
import sqlite3
import sys
import tempfile

import deploy
import prefs

STORES = {
    "waenhancer": {
        "package": "com.wmods.wppenhacer",
        "file": "com.wmods.wppenhacer_preferences.xml",
        # Keys from app:key in res/xml at the pinned 1.6.9 tag, limited to the
        # privacy switches the Xposed hooks read. The live Ghost Mode,
        # Freeze Last Seen and Do Not Disturb toggles are written by the
        # WhatsApp menu into WhatsApp's own WaGlobal prefs, which this does
        # not touch. `ghostmode` here only keeps that menu item available.
        "settings": {
            "ghostmode": True,
            "freezelastseen": False,
            "hideread": False,
            "hideaudioseen": False,
            "hideonceseen": False,
            "hideread_group": False,
            "hidestatusview": False,
            "hidereceipt": False,
            "hidereceipt_unknown": False,
            "ghostmode_t": False,
            "ghostmode_r": False,
            "viewonce": False,
            "lockedchats_enhancer": False,
        },
    },
    "instaeclipse": {
        "package": "ps.reso.instaeclipse",
        "file": "instaeclipse_prefs.xml",
        # Booleans saved and loaded by SettingsManager at the pinned 0.8.2 build,
        # limited to switches whose effect is hiding or blocking rather than
        # changing what the app shows. Strings, paths and per-chat lists are not
        # managed: a wrong type or a guessed list would clobber the app's data.
        "settings": {
            "isGhostModeEnabled": False,
            "isGhostSeen": False,
            "isGhostTyping": False,
            "isGhostScreenshot": False,
            "isGhostViewOnce": False,
            "isGhostStory": False,
            "isGhostLive": False,
            "allowScreenshots": False,
            "keepEphemeralMessages": False,
            "permanentViewMode": False,
            "keepUnsentMessages": False,
            "keepUnsentInChat": False,
            "keepEditHistory": False,
            "disableStoryFlipping": False,
            "disableSearchHistory": False,
            "spoofLastSeen": False,
            "isAdBlockEnabled": False,
            "isAnalyticsBlocked": False,
            "disableTrackingLinks": False,
            "hideSuggestionsInFeed": False,
            "hideThreadsSuggestions": False,
            "hideLikedPosts": False,
            "hideCommunityNotes": False,
            "followingOnlyFeed": False,
            "hidePlusUpsells": False,
            "disableStories": False,
            "disableFeed": False,
            "disableReels": False,
            "disableReelsExceptDM": False,
            "disableExplore": False,
            "disableComments": False,
            "removeMetaAI": False,
            "disableVideoAutoPlay": False,
            "disableDoubleTapLike": False,
            "disableDiscoverPeople": False,
            "disableRepost": False,
            "hideNotesTray": False,
            "hideDmSuggestions": False,
            "hideInstants": False,
            "hideDmBlend": False,
            "hideThreadsButton": False,
            "hideShareCreateGroup": False,
            "hideSpecificChats": False,
            "showHideChatButton": False,
            "showDeletedMessagesButton": False,
            "readReceiptChats": False,
            "openLinksExternally": False,
            "confirmCalls": False,
            "confirmLikes": False,
            "confirmFollows": False,
            "confirmFeedRefresh": False,
            "likeUndo": False,
            "exactTimestamps": False,
            "expandCaptions": False,
            "enablePhotoZoom": False,
            "enableCopyComment": False,
            "enableCaptionCopy": False,
            "showFollowerToast": False,
            "showFeatureToasts": False,
            "enableStoryMentions": False,
            "jumpToFirstMessage": False,
            "translateMessages": False,
            "bulkUnsend": False,
            "chatExport": False,
            "profileFollowsYouLabel": False,
            "hideTabHome": False,
            "hideTabReels": False,
            "hideTabCreate": False,
            "hideTabMessages": False,
            "hideTabActivity": False,
            "hideTabProfile": False,
            "backLeavesHome": False,
        },
    },
    "telgami": {
        "package": "com.aoya.telegami",
        "file": "vector:features",
        # Booleans written by FeaturesFragment.SettingsPreferenceDataStore at the
        # pinned 3.3.4 build. The UI key is camelCase; the stored key is the
        # PascalCase toPascalCase() returns, which is what Config.isFeatureEnabled
        # reads inside Telegram. Ints (ShowDeletedIn, BoostDownload, the clear
        # counters) are not managed.
        "settings": {
            "HideOnlineStatus": False,
            "HideTyping": False,
            "HideStoryViewStatus": False,
            "HideSeenPrivateChat": False,
            "HideSeenChannel": False,
            "MarkMessagesDeleted": False,
            "MarkMessagesEdited": False,
            "PreventSecretMediaDeletion": False,
            "AllowSaveVideos": False,
            "UnlockChannelFeatures": False,
            "FakePremium": False,
            "DisableAds": False,
        },
    },
}


def check_manifest(manifest):
    if set(manifest) != {"package", "file", "settings"}:
        raise ValueError("manifest keys differ")
    store = next((item for item in STORES.values() if item["package"] == manifest["package"]), None)
    if store is None:
        raise ValueError(f"unknown module package {manifest['package']!r}")
    if manifest["file"] != store["file"]:
        raise ValueError(f"prefs file for {manifest['package']} must be {store['file']}")
    unknown = set(manifest["settings"]) - set(store["settings"])
    if unknown:
        raise ValueError(f"unknown settings {sorted(unknown)}")
    for key, value in manifest["settings"].items():
        if type(value) is not bool:
            raise ValueError(f"{key} must be a bool")
        prefs.element(key, value)


def prefs_path(manifest):
    return f"/data/data/{manifest['package']}/shared_prefs/{manifest['file']}"


# Java ObjectOutputStream of a Boolean, produced by a JDK and checked against
# java.io.ObjectStreamConstants. The value byte is the last one.
_JAVA_BOOLEAN = bytes.fromhex(
    "aced0005737200116a6176612e6c616e672e426f6f6c65616e"
    "cd207280d59cfaee0200015a000576616c75657870"
)
VECTOR_DB = "/data/adb/lspd/config/modules_config.db"


def java_boolean(value):
    return _JAVA_BOOLEAN + bytes([1 if value else 0])


def read_boolean(blob):
    if blob is None or not blob.startswith(_JAVA_BOOLEAN) or len(blob) != len(_JAVA_BOOLEAN) + 1:
        return None
    return bool(blob[-1])


def vector_group(manifest):
    marker, _, group = manifest["file"].partition(":")
    if marker != "vector":
        return None
    if not group.isidentifier():
        raise ValueError(f"bad remote prefs group {group!r}")
    return group


def pull_database(device):
    if not prefs.exists(device, VECTOR_DB):
        raise RuntimeError(f"{VECTOR_DB} is missing; Vector is not set up on this phone")
    # Copied aside first: the daemon holds the live file open, and adb pull of a
    # root-only path fails outright.
    copy = "/data/local/tmp/vector-modules_config.db"
    deploy.root_shell(device, "cp", VECTOR_DB, copy)
    deploy.root_shell(device, "chmod", "644", copy)
    local = Path(tempfile.mkdtemp()) / "modules_config.db"
    device.adb("pull", copy, str(local))
    device.shell("rm", "-f", copy)
    return local


def vector_read(db_path, package, group):
    with sqlite3.connect(db_path) as db:
        rows = db.execute(
            'SELECT "key", data FROM configs WHERE module_pkg_name = ? AND user_id = ? AND "group" = ?',
            (package, "0", group),
        ).fetchall()
    return {key: read_boolean(blob) for key, blob in rows}


def vector_write(device, package, group, values):
    """Update only the declared rows, on the phone, so a pull-and-replace cannot
    overwrite a change the daemon made after the copy was taken."""
    statements = [
        "PRAGMA foreign_keys = ON;",
        "INSERT OR IGNORE INTO modules (module_pkg_name, apk_path, enabled) "
        f"VALUES ('{package}', '', 1);",
    ]
    for key, value in values.items():
        blob = "X'" + java_boolean(value).hex() + "'"
        statements.append(
            'INSERT INTO configs (module_pkg_name, user_id, "group", "key", data) '
            f"VALUES ('{package}', 0, '{group}', '{key}', {blob}) "
            'ON CONFLICT (module_pkg_name, user_id, "group", "key") DO UPDATE SET data = excluded.data;'
        )
    script = "BEGIN;\n" + "\n".join(statements) + "\nCOMMIT;"
    local = Path(tempfile.mkdtemp()) / "configs.sql"
    local.write_text(script)
    remote = "/data/local/tmp/vector-configs.sql"
    try:
        device.adb("push", str(local), remote)
        deploy.root_shell(device, "sqlite3", VECTOR_DB, f".read {remote}")
    finally:
        local.unlink()
        local.parent.rmdir()
        device.shell("rm", "-f", remote)


def reconcile_vector(device, manifest, apply):
    package = manifest["package"]
    group = vector_group(manifest)
    local = pull_database(device)
    try:
        current = vector_read(local, package, group)
        changed = [key for key, value in manifest["settings"].items() if current.get(key) is not value]
        for key in changed:
            print(f"{package} {group}: {key}")
        if not changed:
            print(f"{package}: matches")
            return 0
        if not apply:
            return 3
        vector_write(device, package, group, manifest["settings"])
        written = pull_database(device)
        try:
            verified = vector_read(written, package, group)
        finally:
            written.unlink()
            written.parent.rmdir()
        if any(verified.get(key) is not value for key, value in manifest["settings"].items()):
            raise RuntimeError(f"{package} preferences did not match after writing")
    finally:
        local.unlink()
        local.parent.rmdir()
    # Telegram read the store when it started. A running copy keeps the old values.
    device.shell("am", "force-stop", "org.telegram.messenger.web")
    print(f"{package}: verified")
    return 0


def reconcile(device, manifest, apply):
    if vector_group(manifest) is not None:
        return reconcile_vector(device, manifest, apply)
    package = manifest["package"]
    path = prefs_path(manifest)
    changed, merged = prefs.merge(prefs.read(device, path), manifest["settings"])
    for key in changed:
        print(f"{package} pref: {key}")
    if not changed:
        print(f"{package}: matches")
        return 0
    if not apply:
        return 3
    device.shell("am", "force-stop", package)
    prefs.push(device, path, prefs.serialize(merged), prefs.app_uid(device, package))
    # WaEnhancer mirrors this file into the LibXposed store from its own process
    # (RemotePreferencesSync). Nothing re-reads the file until that process starts.
    if package == STORES["waenhancer"]["package"]:
        device.shell("monkey", "-p", package, "-c", "android.intent.category.LAUNCHER", "1")
    if prefs.merge(prefs.read(device, path), manifest["settings"])[0]:
        raise RuntimeError(f"{package} preferences did not match after writing")
    print(f"{package}: verified")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--identity", action="append", default=[], metavar="PROP=VALUE")
    parser.add_argument("--serial")
    parser.add_argument("--check-manifest", action="store_true")
    parser.add_argument("command", choices=("plan", "apply"), nargs="?", default="plan")
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text())
    check_manifest(manifest)
    if args.check_manifest:
        return 0
    if not args.serial:
        parser.error("--serial is required")
    device = deploy.AdbDevice(args.serial)
    prefs.verify_identity(device, dict(item.split("=", 1) for item in args.identity))
    deploy.require_root(device)
    prefs.require_package(device, manifest["package"])
    return reconcile(device, manifest, args.command == "apply")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError) as error:
        sys.exit(f"error: {error}")
