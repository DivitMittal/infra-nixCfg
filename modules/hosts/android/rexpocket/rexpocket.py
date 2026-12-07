"""Plan or apply RexPocket's declared hosts and preferences over adb + root.

RexPocket keeps everything in one SharedPreferences file (`rexpocket.xml`).
The host list is a JSON string under `hosts`; only SSH credentials are sealed
with an on-device keystore key, and declared hosts never carry any.
"""

import argparse
import json
from pathlib import Path
import sys
import tempfile
import xml.etree.ElementTree as ET

import deploy  # modules/hosts/android/keyboard/deploy.py: AdbDevice, root_shell, require_root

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


def element(key, value):
    if isinstance(value, bool):
        return ET.Element("boolean", {"name": key, "value": str(value).lower()})
    if isinstance(value, int):
        return ET.Element("int", {"name": key, "value": str(value)})
    if isinstance(value, float):
        return ET.Element("float", {"name": key, "value": repr(value)})
    if isinstance(value, str):
        node = ET.Element("string", {"name": key})
        node.text = value
        return node
    raise ValueError(f"unsupported preference type for {key}: {type(value).__name__}")


def same(node, wanted):
    if node is None or node.tag != wanted.tag:
        return False
    if wanted.tag == "string":
        return (node.text or "") == (wanted.text or "")
    if wanted.tag == "float":
        return float(node.get("value")) == float(wanted.get("value"))
    return node.get("value") == wanted.get("value")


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


def read(device, path):
    exists = deploy.root_shell(device, "sh", "-c", f'if [ -f "{path}" ]; then echo yes; fi') == "yes"
    return ET.fromstring(deploy.root_shell(device, "cat", path)) if exists else ET.Element("map")


def write(device, path, root, uid):
    with tempfile.NamedTemporaryFile("wb", suffix=".xml", delete=False) as local:
        local.write(b"<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n")
        ET.ElementTree(root).write(local, encoding="utf-8")
        staged = Path(local.name)
    directory = None
    try:
        directory = device.shell("mktemp", "-d", "/data/local/tmp/rexpocket.XXXXXXXX")
        device.adb("push", str(staged), directory + "/prefs.xml")
        parent = str(Path(path).parent)
        deploy.root_shell(device, "mkdir", "-p", parent)
        deploy.root_shell(device, "chown", f"{uid}:{uid}", parent)
        deploy.root_shell(device, "chmod", "771", parent)
        deploy.root_shell(device, "cp", directory + "/prefs.xml", path)
        deploy.root_shell(device, "chown", f"{uid}:{uid}", path)
        deploy.root_shell(device, "chmod", "660", path)
        deploy.root_shell(device, "restorecon", "-R", parent)
    finally:
        staged.unlink()
        if directory is not None:
            device.shell("rm", "-rf", directory)


def verify_identity(device, identity):
    if device.adb("get-state") != "device":
        raise RuntimeError("Unlock the phone and authorize this computer for USB debugging")
    for key, expected in identity.items():
        actual = device.shell("getprop", key)
        if actual != expected:
            raise RuntimeError(f"identity mismatch for {key}: expected {expected!r}, got {actual!r}")


def reconcile(device, package, manifest, apply):
    try:
        installed = device.shell("pm", "path", package).startswith("package:")
    except Exception:  # noqa: BLE001 - pm exits non-zero when absent
        installed = False
    if not installed:
        raise RuntimeError(f"{package} is not installed; run android-rebuild switch first")
    path = prefs_path(package)
    changes, root = desired(read(device, path), manifest)
    for change in changes:
        print(f"rexpocket: {change}")
    if not changes:
        print("rexpocket: matches")
        return 0
    if not apply:
        return 3
    # The app caches prefs in memory and rewrites the file on its next commit.
    device.shell("am", "force-stop", package)
    uid = deploy.root_shell(device, "stat", "-c", "%u", f"/data/data/{package}")
    write(device, path, root, uid)
    remaining, _ = desired(read(device, path), manifest)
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
    verify_identity(device, dict(item.split("=", 1) for item in args.identity))
    deploy.require_root(device)
    return reconcile(device, args.package, manifest, args.command == "apply")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError) as error:
        sys.exit(f"error: {error}")
