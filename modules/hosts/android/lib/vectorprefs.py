"""Merge declared settings into a Vector module's SharedPreferences over adb + root.

WaEnhancer and InstaEclipse both keep their switches in one SharedPreferences
file. The hooks read that file (WaEnhancer mirrors it into LibXposed,
InstaEclipse loads it into FeatureFlags), so writing the file is the setting.
Declared keys are merged. Keys the app wrote and this manifest does not mention
are kept, and dropping a key here does not turn it off on the phone.
"""

import argparse
import json
from pathlib import Path
import sys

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


def reconcile(device, manifest, apply):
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
