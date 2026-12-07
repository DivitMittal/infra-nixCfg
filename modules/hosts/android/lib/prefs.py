"""SharedPreferences XML helpers shared by the root-backed app reconcilers."""

from pathlib import Path
import tempfile
import xml.etree.ElementTree as ET

import deploy  # ../keyboard/deploy.py: AdbDevice, root_shell, require_root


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


def merge(root, values):
    """Return (changed keys, new root) with `values` set and every other key kept."""
    wanted = {key: element(key, value) for key, value in values.items()}
    changed = [key for key, node in wanted.items() if not same(root.find(f"./*[@name='{key}']"), node)]
    result = ET.Element("map")
    result.extend(node for node in root if node.get("name") not in wanted)
    result.extend(wanted.values())
    return changed, result


def exists(device, path):
    return deploy.root_shell(device, "sh", "-c", f'if [ -e "{path}" ]; then echo yes; fi') == "yes"


def read(device, path):
    return ET.fromstring(deploy.root_shell(device, "cat", path)) if exists(device, path) else ET.Element("map")


def serialize(root):
    return b"<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n" + ET.tostring(root, encoding="utf-8")


def push(device, path, data, owner, mode="660", dir_mode="771"):
    """Install `data` at `path` as owner:owner via a staging dir, fixing SELinux labels."""
    with tempfile.NamedTemporaryFile("wb", delete=False) as local:
        local.write(data)
        staged = Path(local.name)
    directory = None
    try:
        directory = device.shell("mktemp", "-d", "/data/local/tmp/android-ext.XXXXXXXX")
        device.adb("push", str(staged), directory + "/file")
        parent = str(Path(path).parent)
        if not exists(device, parent):
            deploy.root_shell(device, "mkdir", "-p", parent)
            deploy.root_shell(device, "chown", f"{owner}:{owner}", parent)
            deploy.root_shell(device, "chmod", dir_mode, parent)
        deploy.root_shell(device, "cp", directory + "/file", path)
        deploy.root_shell(device, "chown", f"{owner}:{owner}", path)
        deploy.root_shell(device, "chmod", mode, path)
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


def require_package(device, package):
    try:
        installed = device.shell("pm", "path", package).startswith("package:")
    except Exception:  # noqa: BLE001 - pm exits non-zero when absent
        installed = False
    if not installed:
        raise RuntimeError(f"{package} is not installed; run android-rebuild switch first")


def app_uid(device, package):
    return deploy.root_shell(device, "stat", "-c", "%u", f"/data/data/{package}")
