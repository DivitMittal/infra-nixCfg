"""hidpi-override: add HiDPI scaling modes to Macs whose displays lack them.

A non-interactive replacement for one-key-hidpi. It writes the same kind of
per-monitor file under /Library/Displays/Contents/Resources/Overrides, sized from
the panel's own native resolution, and works out the display from CoreGraphics so
Intel and Apple Silicon share one code path. Pick a mode afterwards with
displayplacer. Changes need a reconnect or reboot to show up.
"""

import argparse
import ctypes
import os
import plistlib
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path("/Library/Displays/Contents/Resources/Overrides")
WINDOWSERVER = "/Library/Preferences/com.apple.windowserver"
BACKUPS = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "hidpi-override"
KEY = "scale-resolutions"
NATIVE_FLAG = 0x02000000  # kDisplayModeNativeFlag
STEP = 16  # logical width between stops
MIN_WIDTH, MIN_HEIGHT = 800, 600

u32, ptr, size_t = ctypes.c_uint32, ctypes.c_void_p, ctypes.c_size_t


def load(framework, signatures):
    lib = ctypes.CDLL(f"/System/Library/Frameworks/{framework}.framework/{framework}")
    for name, (result, args) in signatures.items():
        getattr(lib, name).restype = result
        getattr(lib, name).argtypes = args
    return lib


def displays():
    cg = load(
        "CoreGraphics",
        {
            "CGGetOnlineDisplayList": (ctypes.c_int32, [u32, ctypes.POINTER(u32), ctypes.POINTER(u32)]),
            "CGDisplayVendorNumber": (u32, [u32]),
            "CGDisplayModelNumber": (u32, [u32]),
            "CGDisplayIsBuiltin": (u32, [u32]),
            "CGDisplayRotation": (ctypes.c_double, [u32]),
            "CGDisplayCopyAllDisplayModes": (ptr, [u32, ptr]),
            "CGDisplayModeGetPixelWidth": (size_t, [ptr]),
            "CGDisplayModeGetPixelHeight": (size_t, [ptr]),
            "CGDisplayModeGetIOFlags": (u32, [ptr]),
        },
    )
    cf = load(
        "CoreFoundation",
        {
            "CFArrayGetCount": (ctypes.c_long, [ptr]),
            "CFArrayGetValueAtIndex": (ptr, [ptr, ctypes.c_long]),
            "CFRelease": (None, [ptr]),
        },
    )
    ids, count = (u32 * 16)(), u32()
    if cg.CGGetOnlineDisplayList(16, ids, ctypes.byref(count)):
        sys.exit("hidpi-override: could not list displays (is a GUI session running?)")

    found = []
    for display in ids[: count.value]:
        native = None
        modes = cg.CGDisplayCopyAllDisplayModes(display, None)
        if modes:
            sizes = [
                (cg.CGDisplayModeGetPixelWidth(m), cg.CGDisplayModeGetPixelHeight(m))
                for m in (cf.CFArrayGetValueAtIndex(modes, i) for i in range(cf.CFArrayGetCount(modes)))
                if cg.CGDisplayModeGetIOFlags(m) & NATIVE_FLAG
            ]
            cf.CFRelease(modes)
            native = max(sizes, key=lambda s: s[0] * s[1], default=None)
        # Overrides describe the unrotated panel.
        if native and round(cg.CGDisplayRotation(display)) % 180 == 90:
            native = native[::-1]
        vendor, product = cg.CGDisplayVendorNumber(display), cg.CGDisplayModelNumber(display)
        found.append(
            {
                "id": f"{vendor:x}:{product:x}",
                "vendor": vendor,
                "product": product,
                "builtin": bool(cg.CGDisplayIsBuiltin(display)),
                "native": native,
            }
        )
    return found


def path_for(root, display):
    return root / f"DisplayVendorID-{display['vendor']:x}" / f"DisplayProductID-{display['product']:x}"


def read(path):
    """The override's contents, {} when there is none. A damaged file is an error, never overwritten."""
    if not path.exists():
        return {}
    try:
        data = plistlib.loads(path.read_bytes())
    except (OSError, plistlib.InvalidFileException, ValueError) as err:
        sys.exit(f"hidpi-override: cannot read {path}: {err}")
    if not isinstance(data, dict):
        sys.exit(f"hidpi-override: {path} is not a dictionary")
    return data


def ladder(width, height):
    """Logical sizes from native down to half, at the panel's aspect."""
    stops = []
    for w in range(width, width // 2 - 1, -STEP):
        h = round(w * height / width)
        if w >= MIN_WIDTH and h >= MIN_HEIGHT:
            stops.append((w, h))
    return stops


def encode(stops):
    """Each size as its 2x backing store, in the plain and the flagged HiDPI form."""
    out = []
    for w, h in stops:
        backing = struct.pack(">II", w * 2, h * 2)
        out += [backing, backing + struct.pack(">II", 1, 0x00200000)]
    return out


def run(root, *cmd):
    subprocess.run([*(["/usr/bin/sudo"] if root == ROOT else []), *cmd], check=True)


def backup(path):
    BACKUPS.mkdir(parents=True, exist_ok=True)
    copy = BACKUPS / f"{path.parent.name}-{path.name}-{time.strftime('%Y%m%d-%H%M%S')}.plist"
    copy.write_bytes(path.read_bytes())
    print(f"  backed up to {copy}")


def write(root, path, data):
    with tempfile.NamedTemporaryFile(delete=False) as tmp:
        tmp.write(plistlib.dumps(data))
    try:
        run(root, "/bin/mkdir", "-p", str(path.parent))
        run(root, "/usr/bin/install", "-m", "644", tmp.name, str(path))
    finally:
        os.unlink(tmp.name)


def pick(found, targets, everything):
    if everything:
        return found
    chosen = []
    for target in targets:
        matches = [d for d in found if d["id"] == target.lower()]
        if not matches:
            sys.exit(f"hidpi-override: no display {target}. See `hidpi-override list`.")
        chosen.append(matches[0])
    if not chosen:
        sys.exit("hidpi-override: name a display from `hidpi-override list`, or pass --all")
    return chosen


def size(text):
    try:
        w, h = (int(n) for n in text.lower().split("x"))
    except ValueError:
        raise argparse.ArgumentTypeError("expected WIDTHxHEIGHT, e.g. 2560x1440") from None
    if not (MIN_WIDTH <= w <= 16384 and MIN_HEIGHT <= h <= 16384):
        raise argparse.ArgumentTypeError("size out of range")
    return w, h


def cmd_list(args, found):
    for d in found:
        native = "{}x{}".format(*d["native"]) if d["native"] else "unknown"
        count = len(read(path_for(args.root, d)).get(KEY, []))
        state = f"override installed ({count} entries)" if count else "no override"
        print(f"{d['id']:<12} {'built-in' if d['builtin'] else 'external':<9} native {native:<10} {state}")


def cmd_enable(args, found):
    chosen = pick(found, args.display, args.all)
    if args.native and len(chosen) > 1:
        sys.exit("hidpi-override: --native applies to one display at a time")
    changed = False
    for d in chosen:
        path = path_for(args.root, d)
        native = args.native or d["native"]
        print(d["id"])
        if not native:
            sys.exit("  native resolution unknown, pass --native WIDTHxHEIGHT")
        data = read(path)
        if data.get(KEY) and not args.force:
            print("  already has an override, left alone (--force replaces it)")
            continue
        stops = ladder(*native)
        if not stops:
            sys.exit(f"  no usable HiDPI sizes for {native[0]}x{native[1]}")
        print("  {} sizes, {}x{} down to {}x{}".format(len(stops), *stops[0], *stops[-1]))
        if args.dry_run:
            print(f"  would write {path}")
            continue
        if data:
            backup(path)
        # Keep keys other tools set (names, icons, EDID patches).
        data.update({"DisplayVendorID": d["vendor"], "DisplayProductID": d["product"], KEY: encode(stops)})
        write(args.root, path, data)
        print(f"  wrote {path}")
        changed = True
    if changed:
        if args.root == ROOT:
            run(args.root, "/usr/bin/defaults", "write", WINDOWSERVER, "DisplayResolutionEnabled", "-bool", "YES")
        print("Reconnect the display or reboot, then choose a size with displayplacer.")


def cmd_disable(args, found):
    for d in pick(found, args.display, args.all):
        path = path_for(args.root, d)
        print(d["id"])
        data = read(path)
        if KEY not in data:
            print("  no override")
            continue
        if args.dry_run:
            print(f"  would remove HiDPI sizes from {path}")
            continue
        backup(path)
        del data[KEY]
        if set(data) <= {"DisplayVendorID", "DisplayProductID"}:
            run(args.root, "/bin/rm", "-f", str(path))
        else:
            write(args.root, path, data)
        print("  removed, takes effect after a reconnect or reboot")


def main():
    parser = argparse.ArgumentParser(prog="hidpi-override", description="Add HiDPI scaling modes to displays that lack them.")
    parser.add_argument("--root", type=Path, default=ROOT, help=argparse.SUPPRESS)  # for tests, skips sudo
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("list", help="show displays and whether they have an override").set_defaults(run=cmd_list)
    for name, handler, text in (
        ("enable", cmd_enable, "install HiDPI sizes, skipping displays that already have them"),
        ("disable", cmd_disable, "remove HiDPI sizes"),
    ):
        p = sub.add_parser(name, help=text)
        p.add_argument("display", nargs="*", help="vendor:product id from `list`")
        p.add_argument("--all", action="store_true", help="every connected display")
        p.add_argument("--dry-run", action="store_true", help="show what would change")
        p.set_defaults(run=handler)
        if name == "enable":
            p.add_argument("--force", action="store_true", help="replace an existing override (backed up first)")
            p.add_argument("--native", type=size, metavar="WxH", help="panel resolution, if detection is wrong")
    args = parser.parse_args()
    try:
        args.run(args, displays())
    except subprocess.CalledProcessError as err:
        sys.exit(f"hidpi-override: command failed: {' '.join(err.cmd)}")


if __name__ == "__main__":
    main()
