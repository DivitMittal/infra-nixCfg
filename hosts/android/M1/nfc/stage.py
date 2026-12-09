"""Stage a Tasker project for explicit import; never modify Tasker's live data."""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

from deploy import AdbDevice
from prefs import verify_identity

DIRECTORY = "/storage/emulated/0/Download/M1-NFC"
TASKER = "net.dinglisch.android.taskerm"


def device_hash(device, path):
    # Distinguish an absent file from a failed adb connection or an unreadable file.
    result = device.shell("sh", "-c", 'if [ -e "$1" ]; then sha256sum "$1"; else echo absent; fi', "sh", path)
    return result.split()[0]


def reconcile(device, identity, files, apply=False):
    verify_identity(device, identity)
    if device.shell("am", "get-current-user") != "0":
        raise ValueError("Switch to Android's owner user before staging")
    installed = device.shell("pm", "list", "packages", TASKER).splitlines()
    if f"package:{TASKER}" not in installed:
        print("Tasker is not installed: install the licensed app before importing.")
    changes = False
    for name, source in files.items():
        path = f"{DIRECTORY}/{name}"
        wanted = hashlib.sha256(source.read_bytes()).hexdigest()
        if device_hash(device, path) == wanted:
            print(f"{name}: staged copy matches")
            continue
        changes = True
        print(f"{name}: {'staging' if apply else 'would stage'}")
        if apply:
            device.shell("mkdir", "-p", DIRECTORY)
            tmp = device.shell("mktemp", f"{DIRECTORY}/.stage.XXXXXXXX")
            try:
                device.adb("push", str(source), tmp)
                if device_hash(device, tmp) != wanted:
                    raise RuntimeError(f"Checksum mismatch for {name}, retaining previous copy")
                device.shell("mv", "-f", tmp, path)
            finally:
                device.shell("rm", "-f", tmp)
    print(f"Import M1-NFC.prj.xml from {DIRECTORY} in Tasker. Staging does not activate it.")
    return 3 if changes and not apply else 0


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--serial", required=True)
    for name in ("identity", "hosts", "project"):
        args.add_argument(f"--{name}", type=Path, required=True)
    args.add_argument("command", choices=("plan", "apply", "verify"), default="plan", nargs="?")
    options = args.parse_args()
    return reconcile(AdbDevice(options.serial), json.loads(options.identity.read_text()),
                     {"hosts.txt": options.hosts, "M1-NFC.prj.xml": options.project},
                     options.command == "apply")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError) as error:
        sys.exit(f"m1-nfc: {getattr(error, 'stderr', None) or error}")
