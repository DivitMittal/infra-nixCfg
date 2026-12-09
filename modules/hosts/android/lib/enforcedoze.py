"""Plan or apply EnforceDoze settings and the Android Doze allowlist over adb + root.

EnforceDoze's in-app "whitelist" is not a private file. WhitelistAppsActivity
reads and writes `dumpsys deviceidle whitelist`. The app's own switches live in
the default SharedPreferences file. Declared settings are merged (other keys
the app wrote, such as its su probe, are kept). The allowlist is additive:
listed packages are added, packages added on the phone are left in place.
"""

import argparse
import json
from pathlib import Path
import re
import sys

import deploy
import prefs

PACKAGE_NAME = re.compile(r"[A-Za-z]\w*(?:\.[A-Za-z_]\w*)+")
SETTINGS = {
    "executionMode": "root",
    "disableWhenCharging": True,
    "autoRotateAndBrightnessFix": False,
    "showPersistentNotif": False,
    "showDisabledNotification": False,
    "ignoreLockscreenTimeout": True,
    "waitForUnlock": False,
    "turnOffWiFiInDoze": False,
    "turnOffDataInDoze": False,
    "turnOnAirplaneInDoze": False,
    "turnOffBluetoothInDoze": False,
    "turnOffGPSInDoze": False,
    "ignoreIfHotspot": True,
    "whitelistMusicAppNetwork": False,
    "whitelistCurrentApp": False,
    "disableMotionSensors": False,
    "turnOffAllSensorsInDoze": False,
    "turnOffBiometricsInDoze": False,
    "turnOnBatterySaverInDoze": False,
    "dozeEnterDelay": 0,
    "disableStats": False,
    "disableLogcat": False,
}


def prefs_path(package):
    return f"/data/data/{package}/shared_prefs/{package}_preferences.xml"


def check_manifest(manifest):
    if set(manifest) != {"package", "allow", "settings"}:
        raise ValueError("manifest keys differ")
    if not PACKAGE_NAME.fullmatch(manifest["package"]):
        raise ValueError(f"bad package name {manifest['package']!r}")
    unknown = set(manifest["settings"]) - set(SETTINGS)
    if unknown:
        raise ValueError(f"unknown EnforceDoze settings {sorted(unknown)}")
    for key, value in manifest["settings"].items():
        if type(value) is not type(SETTINGS[key]):
            raise ValueError(f"{key} must be a {type(SETTINGS[key]).__name__}")
        prefs.element(key, value)
    for package in manifest["allow"]:
        if not PACKAGE_NAME.fullmatch(package):
            raise ValueError(f"bad allowlist package {package!r}")


def parse_allowlist(text):
    """Packages from `dumpsys deviceidle whitelist` (`user,com.example`, one per line)."""
    packages = set()
    for line in text.splitlines():
        parts = [part.strip() for part in line.split(",")]
        if len(parts) == 2 and parts[0] == "user" and PACKAGE_NAME.fullmatch(parts[1]):
            packages.add(parts[1])
    return packages


def reconcile(device, manifest, apply):
    package = manifest["package"]
    current = parse_allowlist(deploy.root_shell(device, "dumpsys", "deviceidle", "whitelist"))
    missing = [name for name in manifest["allow"] if name not in current]
    for name in missing:
        print(f"enforcedoze allow: {name}")

    path = prefs_path(package)
    changed, merged = prefs.merge(prefs.read(device, path), manifest["settings"])
    for key in changed:
        print(f"enforcedoze pref: {key}")
    if not (missing or changed):
        print("enforcedoze: matches")
        return 0
    if not apply:
        return 3

    device.shell("am", "force-stop", package)
    for name in missing:
        deploy.root_shell(device, "dumpsys", "deviceidle", "whitelist", f"+{name}")
    if changed:
        prefs.push(device, path, prefs.serialize(merged), prefs.app_uid(device, package))

    still = [name for name in manifest["allow"]
             if name not in parse_allowlist(deploy.root_shell(device, "dumpsys", "deviceidle", "whitelist"))]
    if still:
        raise RuntimeError(f"Doze allowlist still missing {still}")
    if prefs.merge(prefs.read(device, path), manifest["settings"])[0]:
        raise RuntimeError("EnforceDoze preferences did not match after writing")
    print("enforcedoze: verified")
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
