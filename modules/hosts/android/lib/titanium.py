"""Declare Titanium Web Store extensions without editing Chromium profile files."""

import argparse
import json
from pathlib import Path
import re
import sys

import deploy
import prefs

PACKAGE = "io.github.jqssun.helium"
PROFILE = f"/data/data/{PACKAGE}/app_chrome"
DIRECTORY = f"{PROFILE}/extensions"
UPDATE_URL = "https://clients2.google.com/service/update2/crx"


def check_manifest(ids):
    if not isinstance(ids, list) or not all(isinstance(i, str) and re.fullmatch(r"[a-p]{32}", i) for i in ids):
        raise ValueError("expected Chrome Web Store extension IDs (32 letters a-p each)")
    if len(ids) != len(set(ids)):
        raise ValueError("duplicate extension IDs")


def changes(device, ids):
    wanted = {"external_update_url": UPDATE_URL}
    missing = []
    for extension in ids:
        target = f"{DIRECTORY}/{extension}.json"
        if not prefs.exists(device, target):
            missing.append((extension, target))
        elif json.loads(deploy.root_shell(device, "cat", target)) != wanted:
            raise RuntimeError(f"{target}: existing declaration differs; refusing to overwrite")
    return missing


def verify(device, ids):
    profile = f"{PROFILE}/Default"
    settings = {}
    if prefs.exists(device, f"{profile}/Preferences"):
        raw = deploy.root_shell(device, "cat", f"{profile}/Preferences")
        settings = json.loads(raw).get("extensions", {}).get("settings", {})
    ok = True
    for extension in ids:
        info = settings.get(extension, {})
        installed = prefs.exists(device, f"{profile}/Extensions/{extension}")
        disabled = info.get("disable_reasons") or info.get("state") == 0
        ready = installed and bool(info) and not disabled
        print(f"{extension}: " + ("installed and enabled" if ready else "disabled" if disabled else "not yet installed"))
        ok = ok and ready
    return 0 if ok else 3


def reconcile(device, ids, apply):
    missing = changes(device, ids)
    if not missing:
        print("Titanium: external extension declarations match")
        return 0
    for extension, _ in missing:
        print(f"Titanium: declare {extension}")
    if not apply:
        return 3
    if not prefs.exists(device, PROFILE):
        raise RuntimeError("start Titanium once before applying external extensions")
    uid = prefs.app_uid(device, PACKAGE)
    device.shell("am", "force-stop", PACKAGE)
    data = (json.dumps({"external_update_url": UPDATE_URL}) + "\n").encode()
    for _, target in missing:
        prefs.push(device, target, data, uid, mode="600", dir_mode="700")
    if changes(device, ids):
        raise RuntimeError("Titanium external declarations did not match after writing")
    print("Titanium: declarations verified; installation is asynchronous after launch")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--identity", action="append", default=[])
    parser.add_argument("--serial")
    parser.add_argument("--check-manifest", action="store_true")
    parser.add_argument("command", choices=("plan", "apply", "verify"), nargs="?", default="plan")
    args = parser.parse_args()
    ids = json.loads(args.manifest.read_text())
    check_manifest(ids)
    if args.check_manifest:
        return 0
    if not args.serial:
        parser.error("--serial is required")
    device = deploy.AdbDevice(args.serial)
    prefs.verify_identity(device, dict(x.split("=", 1) for x in args.identity))
    deploy.require_root(device)
    prefs.require_package(device, PACKAGE)
    if args.command == "verify":
        return verify(device, ids)
    return reconcile(device, ids, args.command == "apply")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError) as error:
        sys.exit(f"error: {error}")
