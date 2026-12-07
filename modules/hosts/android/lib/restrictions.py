"""Plan or apply Android managed configurations (application restrictions).

Writes /data/system/users/0/res_<package>.xml, the file UserManagerService
reads for UserManager.getApplicationRestrictions(). Chromium-based browsers
read that bundle as enterprise policy, so this is how Titanium's settings are
declared. Lists and dicts become JSON strings, as Chromium expects.
"""

import argparse
import json
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

import deploy
import prefs

DIRECTORY = "/data/system/users/0"
SYSTEM_UID = "1000"


def path(package):
    return f"{DIRECTORY}/res_{package}.xml"


def encode(value):
    """Python value -> (Android bundle type, text)."""
    if isinstance(value, bool):
        return "b", str(value).lower()
    if isinstance(value, int):
        return "i", str(value)
    if isinstance(value, str):
        return "s", value
    if isinstance(value, (list, dict)):
        return "s", json.dumps(value, separators=(",", ":"))
    raise ValueError(f"unsupported restriction value: {value!r}")


def desired(values):
    return {key: encode(value) for key, value in values.items()}


def parse(xml_text):
    if not xml_text.strip():
        return {}
    root = ET.fromstring(xml_text)
    result = {}
    for entry in root.findall("./entry"):
        if entry.get("m") is not None:
            result[entry.get("key")] = ("sa", json.dumps([v.text or "" for v in entry.findall("value")], separators=(",", ":")))
        else:
            result[entry.get("key")] = (entry.get("type") or "s", (entry.text or "").strip())
    return result


def render(entries):
    root = ET.Element("restrictions")
    for key, (kind, text) in sorted(entries.items()):
        node = ET.SubElement(root, "entry", {"key": key, "type": kind})
        node.text = text
    return b"<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n" + ET.tostring(root, encoding="utf-8")


def read(device, package):
    # Android 12+ stores system XML as binary ABX; abx2xml converts, plain text passes through cat.
    target = path(package)
    if not prefs.exists(device, target):
        return {}
    return parse(deploy.root_shell(device, "sh", "-c", f'abx2xml "{target}" - 2>/dev/null || cat "{target}"'))


def diff(current, wanted):
    keys = sorted(set(current) | set(wanted))
    return [key for key in keys if current.get(key) != wanted.get(key)]


def reconcile(device, manifest, apply):
    status = 0
    for package, values in manifest.items():
        wanted = desired(values)
        current = read(device, package)
        changes = diff(current, wanted)
        if not changes:
            print(f"{package}: restrictions match")
            continue
        print(f"{package}: " + ", ".join(f"{'set' if k in wanted else 'remove'} {k}" for k in changes))
        if not apply:
            status = 3
            continue
        prefs.push(device, path(package), render(wanted), SYSTEM_UID, mode="600")
        if read(device, package) != wanted:
            raise RuntimeError(f"{package}: restrictions did not match after writing")
        # Apps cache restrictions; Chromium re-reads them on start.
        device.shell("am", "force-stop", package)
        print(f"{package}: verified (reopen the app; check chrome://policy for browsers)")
    return status


def check_manifest(manifest):
    if not isinstance(manifest, dict):
        raise ValueError("manifest must map package names to restriction sets")
    for values in manifest.values():
        desired(values)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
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
    for package in manifest:
        prefs.require_package(device, package)
    return reconcile(device, manifest, args.command == "apply")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError) as error:
        sys.exit(f"error: {error}")
