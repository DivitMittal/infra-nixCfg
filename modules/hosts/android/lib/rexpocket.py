"""Plan or apply RexPocket's declared hosts and preferences over adb + root.

RexPocket keeps everything in one SharedPreferences file (`rexpocket.xml`).
The host list is a JSON string under `hosts`; only SSH credentials are sealed
with an on-device keystore key, and declared hosts never carry any.
"""

import argparse
import json
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

import deploy  # ../keyboard/deploy.py
import prefs
from prefs import element, same

HOSTS_KEY = "hosts"
HOST_FIELDS = {"id", "label", "host", "port", "plaintext", "viaTailscale",
               "sshUser", "sshPassword", "sshPrivateKey", "sshPassphrase", "sshHostKey"}


def prefs_path(package):
    return f"/data/user/0/{package}/shared_prefs/rexpocket.xml"


def check_manifest(manifest):
    hosts = manifest.get("hosts")
    if not isinstance(hosts, list) or not isinstance(manifest.get("settings"), dict):
        raise ValueError("manifest needs a hosts list and a settings object")
    ids = set()
    for host in hosts:
        if set(host) != HOST_FIELDS:
            raise ValueError(f"host fields differ from RexPocket's: {sorted(set(host) ^ HOST_FIELDS)}")
        if not host["host"] or host["id"] in ids:
            raise ValueError(f"empty or duplicate host: {host['label']!r}")
        if any(host[k] for k in ("sshUser", "sshPassword", "sshPrivateKey", "sshPassphrase")):
            raise ValueError("SSH hosts cannot be declared: their credentials are sealed by the phone's keystore")
        ids.add(host["id"])
    if HOSTS_KEY in manifest["settings"]:
        raise ValueError("declare hosts under `hosts`, not `settings`")
    for key, value in manifest["settings"].items():
        element(key, value)  # raises on unsupported types


def current_hosts(root):
    node = root.find(f"./string[@name='{HOSTS_KEY}']")
    if node is None or not node.text:
        return []
    try:
        return json.loads(node.text)
    except json.JSONDecodeError:
        return None


def desired(root, manifest):
    """Return (changes, new root). Hosts are replaced wholesale; settings are merged."""
    changes = []
    hosts = manifest["hosts"]
    if current_hosts(root) != hosts:
        changes.append("hosts: " + ", ".join(h["label"] for h in hosts) if hosts else "hosts: clear")
    wanted = {HOSTS_KEY: element(HOSTS_KEY, json.dumps(hosts, separators=(",", ":")))}
    wanted.update({key: element(key, value) for key, value in manifest["settings"].items()})
    for key, node in wanted.items():
        if key != HOSTS_KEY and not same(root.find(f"./*[@name='{key}']"), node):
            changes.append(f"setting {key}")
    result = ET.Element("map")
    for node in root:
        if node.get("name") not in wanted:
            result.append(node)
    result.extend(wanted.values())
    return changes, result


def reconcile(device, package, manifest, apply):
    prefs.require_package(device, package)
    path = prefs_path(package)
    changes, root = desired(prefs.read(device, path), manifest)
    for change in changes:
        print(f"rexpocket: {change}")
    if not changes:
        print("rexpocket: matches")
        return 0
    if not apply:
        return 3
    # The app caches prefs in memory and rewrites the file on its next commit.
    device.shell("am", "force-stop", package)
    prefs.push(device, path, prefs.serialize(root), prefs.app_uid(device, package))
    remaining, _ = desired(prefs.read(device, path), manifest)
    if remaining:
        raise RuntimeError("RexPocket preferences did not match after writing: " + "; ".join(remaining))
    print("rexpocket: verified")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--package", default="me.leaver.rexpocket")
    parser.add_argument("--identity", action="append", default=[], metavar="PROP=VALUE")
    parser.add_argument("--serial")
    parser.add_argument("--check-manifest", action="store_true", help="validate the manifest and exit")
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
    return reconcile(device, args.package, manifest, args.command == "apply")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError) as error:
        sys.exit(f"error: {error}")
