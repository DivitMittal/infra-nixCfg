"""Plan or apply E1's TWRP settings while the Show is in recovery.

TWRP stores settings in .twrps (InfoManager): a little-endian file version
(0x00010010) followed by records of uint16 length, bytes, trailing NUL, for the
name and then the value. Only the keys in the manifest are changed. Every other
record, including ones this version of TWRP uses and upstream does not, is
copied through untouched.
"""

import argparse
import hashlib
import json
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

FILE_VERSION = 0x00010010
CANDIDATES = (
    "/data/media/0/TWRP/.twrps",
    "/sdcard/TWRP/.twrps",
)
# TWRP's adbd ignores stdin for exec-in, so writes are pushed here first.
UPLOAD = "/tmp/infra-nixcfg-twrps"
KEY = r"[A-Za-z_][A-Za-z0-9_]{0,62}"


def desired(config):
    if not isinstance(config, dict) or not config:
        raise ValueError("settings manifest must be a non-empty object")
    result = {}
    for key, value in config.items():
        if not isinstance(key, str) or not re.fullmatch(KEY, key):
            raise ValueError(f"invalid settings key {key!r}")
        if not isinstance(value, str) or any(ord(c) < 32 or ord(c) == 127 for c in value):
            raise ValueError(f"{key} must be a single-line string")
        result[key] = value
    return result


def parse(blob):
    """Return (records, trailing). records is a list of (name, value) in order."""
    if len(blob) < 4:
        raise ValueError(".twrps is too short to be an InfoManager file")
    version = struct.unpack_from("<I", blob)[0]
    if version != FILE_VERSION:
        raise ValueError(f".twrps version is {version:#x}, expected {FILE_VERSION:#x}")
    records, pos = [], 4
    while pos < len(blob):
        if blob[pos:].strip(b"\x00") == b"":
            break
        name, pos = _field(blob, pos)
        value, pos = _field(blob, pos)
        records.append((name, value))
    return records, blob[pos:]


def _field(blob, pos):
    if pos + 2 > len(blob):
        raise ValueError(".twrps truncated in a record header")
    length = struct.unpack_from("<H", blob, pos)[0]
    pos += 2
    if length < 1 or length > 512 or pos + length > len(blob):
        raise ValueError(".twrps record length is out of range")
    raw = blob[pos:pos + length]
    if raw[-1] != 0 or b"\x00" in raw[:-1]:
        raise ValueError(".twrps record is not a single NUL-terminated string")
    return raw[:-1].decode("utf-8"), pos + length


def render(records, trailing):
    out = bytearray(struct.pack("<I", FILE_VERSION))
    for name, value in records:
        for text in (name, value):
            raw = text.encode("utf-8") + b"\x00"
            out += struct.pack("<H", len(raw)) + raw
    return bytes(out) + trailing


def changes(records, wanted):
    """Replace declared keys in place. A missing key is appended."""
    present = {}
    for name, _ in records:
        present[name] = present.get(name, 0) + 1
    duplicated = sorted(name for name, count in present.items() if count > 1 and name in wanted)
    if duplicated:
        raise ValueError(f".twrps repeats declared keys: {', '.join(duplicated)}")
    drift, updated = [], []
    seen = set()
    for name, value in records:
        if name in wanted and value != wanted[name]:
            drift.append((name, value, wanted[name]))
            value = wanted[name]
        seen.add(name)
        updated.append((name, value))
    for name, value in wanted.items():
        if name not in seen:
            drift.append((name, None, value))
            updated.append((name, value))
    return updated, drift


def deploy(serial, wanted, apply, run=None):
    run = run or _adb
    identity = run(serial, "getprop ro.product.device && getprop ro.bootmode && getprop ro.twrp.boot")
    lines = identity.decode().splitlines()
    if lines[:1] != ["cronos"] or not ({"recovery", "1"} & set(lines[1:])):
        raise ValueError("target must be the Echo Show 5 (cronos) booted into TWRP")
    found = None
    for path in CANDIDATES:
        try:
            blob = run(serial, f"test -f '{path}' && test ! -L '{path}' && cat '{path}'")
        except subprocess.CalledProcessError:
            continue
        found = (path, blob)
        break
    if found is None:
        raise ValueError("no .twrps in TWRP or /data/media; open recovery and mount data first")
    path, blob = found
    records, trailing = parse(blob)
    updated, drift = changes(records, wanted)
    rendered = render(updated, trailing)
    for name, old, new in drift:
        print(f"{path}: {name}: {old!r} -> {new!r}")
    if not drift:
        print(f"{path} already matches.")
        return 0
    if not apply:
        return 3
    digest = hashlib.sha256(blob).hexdigest()
    run(serial, f'''set -eu
p='{path}'
test -f "$p" && test ! -L "$p"
tmp="$p.infra-nixcfg"
trap 'rm -f "$tmp"' EXIT
cat '{UPLOAD}' > "$tmp"
rm -f '{UPLOAD}'
current=$(sha256sum "$p")
test "${{current%% *}}" = '{digest}'
cat "$tmp" > "$p"
rm -f "$tmp"
''', rendered)
    if run(serial, f"cat '{path}'") != rendered:
        raise ValueError(f"verification failed for {path}; re-run plan")
    print(f"{path} applied and verified. Reboot recovery once so TWRP reloads it.")
    return 0


def _adb(serial, command, data=None):
    adb = ["adb", "-s", serial]
    if data is not None:
        with tempfile.NamedTemporaryFile() as staged:
            staged.write(data)
            staged.flush()
            subprocess.run(adb + ["push", staged.name, UPLOAD], stdout=subprocess.DEVNULL,
                           check=True, timeout=20)
    return subprocess.run(adb + ["exec-out" if data is None else "shell", command],
                          stdout=subprocess.PIPE, check=True, timeout=20).stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--serial", required=True)
    parser.add_argument("action", choices=("plan", "apply"))
    args = parser.parse_args()
    try:
        return deploy(args.serial, desired(json.loads(args.manifest.read_text())),
                      args.action == "apply")
    except (OSError, ValueError, subprocess.SubprocessError, UnicodeError) as exc:
        print(f"e1-twrp: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
