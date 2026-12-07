"""Plan or apply Syncthing-Fork (com.github.catfriend1.syncthingfork) over adb + root.

Without opening the app this:
  * generates keys + config.xml with the app's own native binary if missing
    (what the onboarding "generate keys" step does),
  * sets the local device name, declared remote devices and folders in
    config.xml (other devices/folders added on the phone are kept),
  * sets app preferences (run in background, run conditions, ...),
  * creates folder directories with their .stfolder marker, and
  * restarts the service so Syncthing re-reads config.xml.

Permissions that gate onboarding (all-files access, notifications, local
network, battery) are declared in device.nix, not here.
Prints the phone's device ID; --pair-local adds it to this computer's Syncthing.
"""

import argparse
import json
from pathlib import Path
import sys
import urllib.request
import xml.etree.ElementTree as ET

import deploy
import prefs

RECEIVER = "com.nutomic.syncthingandroid.receiver.AppConfigReceiver"


def files_dir(package):
    return f"/data/data/{package}/files"


def config_path(package):
    return files_dir(package) + "/config.xml"


def prefs_path(package):
    return f"/data/data/{package}/shared_prefs/{package}_preferences.xml"


def binary(device, package):
    apk = device.shell("pm", "path", package).splitlines()[0].removeprefix("package:")
    return str(Path(apk).parent / "lib" / "arm64" / "libsyncthingnative.so")


def native(device, package, *args):
    env = f"STHOMEDIR={files_dir(package)} HOME=/storage/emulated/0 STNOUPGRADE=1"
    return deploy.root_shell(device, "sh", "-c", f"{env} {binary(device, package)} {' '.join(args)}")


def ensure_config(device, package, apply):
    if prefs.exists(device, config_path(package)):
        return False
    print("syncthing: generate keys and config.xml")
    if not apply:
        return True
    uid = prefs.app_uid(device, package)
    device.shell("am", "force-stop", package)
    native(device, package, "generate")
    deploy.root_shell(device, "chown", "-R", f"{uid}:{uid}", files_dir(package))
    deploy.root_shell(device, "restorecon", "-R", files_dir(package))
    if not prefs.exists(device, config_path(package)):
        raise RuntimeError("syncthing generate did not create config.xml")
    return True


def device_id(device, package):
    return native(device, package, "device-id").strip()


def child(parent, tag, attrs=None, text=None):
    node = ET.SubElement(parent, tag, attrs or {})
    if text is not None:
        node.text = text
    return node


def insert(root, node):
    """Keep Syncthing's usual order: folders, then devices, then gui/options/defaults."""
    tags = [c.tag for c in root]
    for anchor in (("device", "gui") if node.tag == "folder" else ("gui",)):
        if anchor in tags:
            root.insert(tags.index(anchor), node)
            return
    root.append(node)


def apply_config(root, local_id, manifest):
    """Mutate config.xml's root to the declaration. Returns a list of changes."""
    changes = []
    devices = {d.get("id"): d for d in root.findall("./device")}

    local = devices.get(local_id)
    if local is None:
        raise RuntimeError("config.xml has no entry for this device")
    if local.get("name") != manifest["name"]:
        local.set("name", manifest["name"])
        changes.append(f"name {manifest['name']}")

    for name, spec in manifest["devices"].items():
        node = devices.get(spec["id"])
        if node is None:
            node = ET.Element("device", {"id": spec["id"], "name": name, "compression": "metadata",
                                         "introducer": "false", "skipIntroductionRemovals": "false",
                                         "introducedBy": ""})
            for address in spec["addresses"]:
                child(node, "address", text=address)
            child(node, "paused", text="false")
            child(node, "autoAcceptFolders", text="false")
            insert(root, node)
            devices[spec["id"]] = node
            changes.append(f"add device {name}")
            continue
        if node.get("name") != name:
            node.set("name", name)
            changes.append(f"rename device {name}")
        if [a.text for a in node.findall("./address")] != spec["addresses"]:
            for a in node.findall("./address"):
                node.remove(a)
            for i, address in enumerate(spec["addresses"]):
                a = ET.Element("address")
                a.text = address
                node.insert(i, a)
            changes.append(f"addresses of {name}")

    ids = {name: spec["id"] for name, spec in manifest["devices"].items()}
    folders = {f.get("id"): f for f in root.findall("./folder")}
    for folder_id, spec in manifest["folders"].items():
        node = folders.get(folder_id)
        attrs = {"label": spec["label"], "path": spec["path"], "type": spec["type"]}
        if node is None:
            node = ET.Element("folder", {"id": folder_id, **attrs, "rescanIntervalS": "3600",
                                         "fsWatcherEnabled": "true", "fsWatcherDelayS": "10",
                                         "ignorePerms": "true", "autoNormalize": "true"})
            child(node, "filesystemType", text="basic")
            child(node, "device", {"id": local_id, "introducedBy": ""})
            insert(root, node)
            changes.append(f"add folder {folder_id}")
        else:
            for key, value in attrs.items():
                if node.get(key) != value:
                    node.set(key, value)
                    changes.append(f"folder {folder_id} {key}")
        shared = {d.get("id") for d in node.findall("./device")}
        position = max((i for i, c in enumerate(node) if c.tag == "device"), default=0) + 1
        for peer in spec["devices"]:
            if ids[peer] not in shared:
                node.insert(position, ET.Element("device", {"id": ids[peer], "introducedBy": ""}))
                position += 1
                changes.append(f"share {folder_id} with {peer}")
    return changes


def check_manifest(manifest):
    if set(manifest) != {"package", "name", "devices", "folders", "settings"}:
        raise ValueError("manifest keys differ")
    for folder_id, spec in manifest["folders"].items():
        unknown = set(spec["devices"]) - set(manifest["devices"])
        if unknown:
            raise ValueError(f"folder {folder_id} shares with undeclared devices {sorted(unknown)}")
        if not spec["path"].startswith("/storage/emulated/0/"):
            raise ValueError(f"folder {folder_id} must live under /storage/emulated/0")
        if spec["type"] not in ("sendreceive", "sendonly", "receiveonly", "receiveencrypted"):
            raise ValueError(f"folder {folder_id}: bad type {spec['type']}")
    for spec in manifest["devices"].values():
        if len(spec["id"].replace("-", "")) != 56:
            raise ValueError(f"bad device ID {spec['id']}")
    for key, value in manifest["settings"].items():
        prefs.element(key, value)


def read_config(device, package):
    return ET.fromstring(deploy.root_shell(device, "cat", config_path(package)))


def reconcile(device, manifest, apply):
    package = manifest["package"]
    generated = ensure_config(device, package, apply)
    if generated and not apply:
        print("syncthing: remaining changes are planned after key generation")
        return 3
    local_id = device_id(device, package)
    print(f"syncthing: device ID {local_id}")

    root = read_config(device, package)
    config_changes = apply_config(root, local_id, manifest)
    settings = dict(manifest["settings"], localDeviceID=local_id)
    pref_changes, pref_root = prefs.merge(prefs.read(device, prefs_path(package)), settings)
    missing_dirs = [s["path"] for s in manifest["folders"].values()
                    if not prefs.exists(device, s["path"] + "/.stfolder")]

    for change in config_changes:
        print(f"syncthing config: {change}")
    for key in pref_changes:
        print(f"syncthing pref: {key}")
    for folder in missing_dirs:
        print(f"syncthing folder: create {folder}/.stfolder")
    if not (config_changes or pref_changes or missing_dirs or generated):
        print("syncthing: matches")
        return 0
    if not apply:
        return 3

    uid = prefs.app_uid(device, package)
    device.shell("am", "force-stop", package)
    for folder in missing_dirs:
        device.shell("mkdir", "-p", folder + "/.stfolder")
    if config_changes:
        data = b'<?xml version="1.0" encoding="UTF-8"?>\n' + ET.tostring(root, encoding="utf-8")
        prefs.push(device, config_path(package), data, uid, mode="600")
    if pref_changes:
        prefs.push(device, prefs_path(package), prefs.serialize(pref_root), uid)

    if apply_config(read_config(device, package), local_id, manifest):
        raise RuntimeError("config.xml did not match after writing")
    if prefs.merge(prefs.read(device, prefs_path(package)), settings)[0]:
        raise RuntimeError("Syncthing preferences did not match after writing")
    if manifest["settings"].get("broadcast_service_control"):
        device.shell("am", "broadcast", "-a", f"{package}.action.FOLLOW", "-n", f"{package}/{RECEIVER}")
    print("syncthing: verified")
    return 0


def pair_local(local_name, phone_name, phone_id, folders):
    """Point this computer's Syncthing at the phone's device ID over its REST API."""
    config = next((p for p in (Path.home() / "Library/Application Support/Syncthing/config.xml",
                               Path.home() / ".local/state/syncthing/config.xml",
                               Path.home() / ".config/syncthing/config.xml") if p.exists()), None)
    if config is None:
        raise RuntimeError("no local Syncthing config.xml found")
    gui = ET.parse(config).getroot().find("./gui")
    base = "http://" + gui.find("address").text
    headers = {"X-API-Key": gui.find("apikey").text, "Content-Type": "application/json"}

    def call(method, path, body=None):
        data = None if body is None else json.dumps(body).encode()
        with urllib.request.urlopen(urllib.request.Request(base + path, data, headers, method=method)) as r:
            text = r.read()
            return json.loads(text) if text else None

    for stale in call("GET", "/rest/config/devices"):
        if stale["name"] == phone_name and stale["deviceID"] != phone_id:
            call("DELETE", f"/rest/config/devices/{stale['deviceID']}")
            print(f"{local_name}: removed stale {phone_name} {stale['deviceID'][:7]}")
    call("PUT", f"/rest/config/devices/{phone_id}",
         {"deviceID": phone_id, "name": phone_name, "addresses": ["dynamic"]})
    for folder_id in folders:
        folder = call("GET", f"/rest/config/folders/{folder_id}")
        if phone_id not in {d["deviceID"] for d in folder["devices"]}:
            folder["devices"].append({"deviceID": phone_id})
            call("PUT", f"/rest/config/folders/{folder_id}", folder)
            print(f"{local_name}: shared {folder_id} with {phone_name}")
    print(f"{local_name}: paired with {phone_name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--identity", action="append", default=[], metavar="PROP=VALUE")
    parser.add_argument("--serial")
    parser.add_argument("--check-manifest", action="store_true")
    parser.add_argument("--pair-local", metavar="NAME",
                        help="after apply, add the phone to this computer's Syncthing (NAME = this computer's declared device)")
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
    status = reconcile(device, manifest, args.command == "apply")
    if args.pair_local and args.command == "apply":
        if args.pair_local not in manifest["devices"]:
            raise ValueError(f"{args.pair_local} is not a declared device")
        shared = [f for f, s in manifest["folders"].items() if args.pair_local in s["devices"]]
        pair_local(args.pair_local, manifest["name"], device_id(device, manifest["package"]), shared)
    return status


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError) as error:
        sys.exit(f"error: {error}")
