"""Plan or apply UniClipboard (Unic) Android settings over adb + root.

The app keeps its sync switches in SharedPreferences
(`shared_prefs/unic.background-sync.xml`) and its telemetry opt-in in
`files/unic-v2/mobile-telemetry.json` (a bare JSON boolean). Declared
settings are merged; keys the app wrote itself are kept. Space membership
(device key, paired peers) is not touched: pairing stays a one-time
`unic device add` on a desk host plus a join in the app.
"""

import argparse
import json
from pathlib import Path
import re
import sys

import deploy
import prefs

PACKAGE_NAME = re.compile(r"[A-Za-z]\w*(?:\.[A-Za-z_]\w*)+")
# Keys observed in unic.background-sync.xml at 3.6.0 (build 244).
SETTINGS = {
    "device_name": "",
    "enabled": True,
    "automatic_capture": True,
    "auto_apply_received": False,
}


def prefs_path(package):
    return f"/data/data/{package}/shared_prefs/unic.background-sync.xml"


def telemetry_path(package):
    return f"/data/data/{package}/files/unic-v2/mobile-telemetry.json"


def check_manifest(manifest):
    if set(manifest) != {"package", "settings", "telemetry"}:
        raise ValueError("manifest keys differ")
    if not PACKAGE_NAME.fullmatch(manifest["package"]):
        raise ValueError(f"bad package name {manifest['package']!r}")
    unknown = set(manifest["settings"]) - set(SETTINGS)
    if unknown:
        raise ValueError(f"unknown UniClipboard settings {sorted(unknown)}")
    for key, value in manifest["settings"].items():
        if type(value) is not type(SETTINGS[key]):
            raise ValueError(f"{key} must be a {type(SETTINGS[key]).__name__}")
        prefs.element(key, value)
    if manifest["telemetry"] is not None and type(manifest["telemetry"]) is not bool:
        raise ValueError("telemetry must be a bool or null")


def read_telemetry(device, path):
    if not prefs.exists(device, path):
        return None
    return json.loads(deploy.root_shell(device, "cat", path) or "null")


def reconcile(device, manifest, apply):
    package = manifest["package"]
    path = prefs_path(package)
    changed, merged = prefs.merge(prefs.read(device, path), manifest["settings"])
    for key in changed:
        print(f"uniclipboard pref: {key}")
    tpath = telemetry_path(package)
    want_telemetry = manifest["telemetry"]
    telemetry_drift = want_telemetry is not None and read_telemetry(device, tpath) != want_telemetry
    if telemetry_drift:
        print(f"uniclipboard telemetry: {json.dumps(want_telemetry)}")
    if not (changed or telemetry_drift):
        print("uniclipboard: matches")
        return 0
    if not apply:
        return 3

    owner = prefs.app_uid(device, package)
    device.shell("am", "force-stop", package)
    if changed:
        prefs.push(device, path, prefs.serialize(merged), owner)
    if telemetry_drift:
        prefs.push(device, tpath, json.dumps(want_telemetry).encode(), owner, mode="600", dir_mode="700")

    if prefs.merge(prefs.read(device, path), manifest["settings"])[0]:
        raise RuntimeError("UniClipboard preferences did not match after writing")
    if want_telemetry is not None and read_telemetry(device, tpath) != want_telemetry:
        raise RuntimeError("UniClipboard telemetry did not match after writing")
    # Bring the background sync service back up with the new settings.
    device.shell("monkey", "-p", package, "-c", "android.intent.category.LAUNCHER", "1")
    print("uniclipboard: verified")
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
