"""Manage M1's system-wide Unexpected Keyboard, not Termux Launcher's keyboard.

The app's own split option needs a screen at least 600 dp wide (or landscape), so it
never splits in portrait on M1. Two layouts are installed instead: TLTR with a gap
built in for portrait, and plain TLTR for landscape, which the app splits itself.
"""

import argparse
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET
from xml.etree.ElementTree import ParseError

import deploy

# Key-width units; rows are 10 wide, so 0.6 is about 6% of the keyboard.
SPLIT_GAP = 0.6
# Index into the installed layouts. The app uses the landscape one from 600 dp up.
LAYOUT_INDEXES = {"current_layout_portrait": 0, "current_layout_landscape": 1}
# Flat, terminal-like look: pitch black, square cells told apart by hairlines only.
STYLE = {
    "theme": "altblack",  # #000000 keys and background, 1dp #2a2a2a outlines
    # Percent. Key width is fixed by the ten columns, so this sets the key shape:
    # 23 is almost square, 35 is nearly 2:1.
    "keyboard_height": 23,
    "character_size": 1.3,  # labels scale with key height; keeps them readable
    "horizontal_margin_portrait": 0,  # dp; the width goes to the keys
    "key_horizontal_margin": 1.0,
    "key_vertical_margin": 1.0,
}
PREFS = LAYOUT_INDEXES | STYLE
PREF_TAGS = {int: "int", float: "float", str: "string"}
_read_prefs = deploy.read_prefs
_write_prefs = deploy.write_prefs


def split_layout(layout_xml, gap=SPLIT_GAP):
    """Part every row at its split_before / split_at marker."""
    root = ET.fromstring(layout_xml)
    root.set("name", f"{root.get('name', 'Layout')} split")
    for number, row in enumerate(root.findall("row"), 1):
        parted = 0
        for index, key in enumerate(list(row)):
            before = key.attrib.pop("split_before", None) == "true"
            at = key.attrib.pop("split_at", None)
            if at is not None:
                left_width = float(at)
                right_width = float(key.get("width", "1")) - left_width
                if left_width <= 0 or right_width <= 0:
                    raise ValueError(f"split_at is outside its key in row {number}")
                right = ET.Element("key", {"c": key.get("c", "")})
                for side in ("e", "ne", "se"):
                    if side in key.attrib:
                        right.set(side, key.attrib.pop(side))
                key.set("width", f"{left_width:g}")
                right.set("width", f"{right_width:g}")
                right.set("shift", f"{gap:g}")
                row.insert(index + 1, right)
                parted += 1
            elif before:
                key.set("shift", f"{float(key.get('shift', '0')) + gap:g}")
                parted += 1
        if parted != 1:
            raise ValueError(f"Expected one split marker in row {number}, found {parted}")
    return ET.tostring(root, encoding="unicode")


def desired_layouts(layout_xml):
    return [{"kind": "custom", "xml": xml} for xml in (split_layout(layout_xml), layout_xml)]


def pref_value(root, name):
    element = root.find(f"./*[@name='{name}']")
    if element is None:
        return None
    if element.tag == "string":
        return element.text or ""
    return {"int": int, "float": float}.get(element.tag, str)(element.get("value"))


def read_prefs(device, prefs):
    """Report the layouts as missing when any other managed preference has drifted."""
    root, current = _read_prefs(device, prefs)
    if any(pref_value(root, name) != value for name, value in PREFS.items()):
        return root, None
    return root, current


def write_prefs(device, prefs, root, layout_xml, uid):
    for name, value in PREFS.items():
        for element in root.findall(f"./*[@name='{name}']"):
            root.remove(element)
        element = ET.SubElement(root, PREF_TAGS[type(value)], {"name": name})
        if isinstance(value, str):
            element.text = value
        else:
            element.set("value", str(value))
    _write_prefs(device, prefs, root, layout_xml, uid)


# The shared reconciler looks these up at call time.
deploy.desired_layouts = desired_layouts
deploy.read_prefs = read_prefs
deploy.write_prefs = write_prefs


def verify(device):
    if device.adb("get-state") != "device":
        raise RuntimeError("Unlock M1 and authorize this computer for USB debugging")
    for key, expected in {"ro.product.model": "CPH2767", "ro.product.device": "OP612DL1"}.items():
        actual = device.shell("getprop", key)
        if actual != expected:
            raise RuntimeError(f"M1 identity mismatch for {key}: expected {expected!r}, got {actual!r}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--layout", type=Path, required=True)
    parser.add_argument("--serial", required=True)
    parser.add_argument("command", choices=("plan", "apply"), nargs="?", default="plan")
    args = parser.parse_args()
    device = deploy.AdbDevice(args.serial)
    verify(device)
    deploy.require_root(device)
    return deploy.reconcile(device, args.layout.read_text(), args.command == "apply")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as error:
        print(f"M1 keyboard: {(error.stderr or '').strip() or error}", file=sys.stderr)
        sys.exit(1)
    except (OSError, ParseError, RuntimeError, ValueError) as error:
        print(f"M1 keyboard: {error}", file=sys.stderr)
        sys.exit(1)
