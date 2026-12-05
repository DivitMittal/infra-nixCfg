"""Plan or apply M1's native AERA palette in recovery mode."""

import argparse
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

FILES = (
    "/data/recovery/AERA/early-ui.conf",
    "/data/media/0/AERA/preferences.conf",
)


def palette(config):
    if set(config) != {"theme", "accent", "themed_home_icons"}:
        raise ValueError("expected theme, accent, and themed_home_icons")
    theme, accent, icons = (config[k] for k in ("theme", "accent", "themed_home_icons"))
    if not isinstance(theme, str) or not re.fullmatch(r"[a-z][a-z0-9_-]*", theme):
        raise ValueError("theme must be a native AERA preset name")
    if not isinstance(accent, str) or not re.fullmatch(r"[0-9a-fA-F]{6}", accent):
        raise ValueError("accent must be six hexadecimal digits without #")
    if not isinstance(icons, bool):
        raise ValueError("themed_home_icons must be a boolean")
    return {"theme": theme.encode(), "accent": accent.lower().encode(),
            "themed_home_icons": b"1" if icons else b"0"}


def changes(original, desired):
    result = original
    drift = []
    for key, value in desired.items():
        pattern = re.compile(rb"(?m)^" + key.encode() + rb"=([^\r\n]*)")
        matches = list(pattern.finditer(result))
        if len(matches) != 1:
            raise ValueError(f"expected exactly one {key}= line, found {len(matches)}")
        if matches[0][1] != value:
            drift.append((key, matches[0][1], value))
            result = pattern.sub(lambda _: key.encode() + b"=" + value, result)
    return result, drift


def deploy(serial, desired, apply):
    def adb(command, data=None):
        return subprocess.run(
            ["adb", "-s", serial, "shell", "-T", command], input=data,
            stdout=subprocess.PIPE, check=True, timeout=20,
        ).stdout

    identity = adb("getprop ro.bootmode && getprop ro.product.device && getprop ro.product.name")
    if identity.splitlines() != [b"recovery", b"macan", b"aera_macan"]:
        raise ValueError("target must be a OnePlus 15R (macan) booted into AERA recovery")
    pending = []
    for path in FILES:
        try:
            original = adb(f"test -f '{path}' && test ! -L '{path}' && cat '{path}'")
        except subprocess.CalledProcessError as exc:
            raise ValueError(f"cannot read {path}; unlock /data in AERA first") from exc
        updated, drift = changes(original, desired)
        for key, old, new in drift:
            print(f"{path}: {key}: {old!r} -> {new.decode()}")
        if drift:
            pending.append((path, original, updated))
    if not pending:
        print("AERA theme already matches in both preference files.")
        return 0
    if not apply:
        return 3
    for path, original, updated in pending:
        digest = hashlib.sha256(original).hexdigest()
        # Copy metadata first, write through a temp file on the same filesystem, then rename.
        # The digest guard avoids overwriting settings edited since the plan was read.
        adb(f'''set -eu
p='{path}'
test -f "$p" && test ! -L "$p"
tmp=$(mktemp "$p.infra-nixcfg.XXXXXX")
trap 'rm -f "$tmp"' EXIT
cp --preserve=mocx "$p" "$tmp"
cat > "$tmp"
current=$(sha256sum "$p")
test "${{current%% *}}" = '{digest}'
mv -f "$tmp" "$p"
''', updated)
        if adb(f"cat '{path}'") != updated:
            raise ValueError(f"verification failed for {path}; re-run plan")
    print("AERA theme applied and verified. Re-enter recovery to load it.")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--serial", required=True)
    parser.add_argument("action", choices=("plan", "apply"))
    args = parser.parse_args()
    try:
        return deploy(args.serial, palette(json.loads(args.manifest.read_text())),
                      args.action == "apply")
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        print(f"m1-aera-theme: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
