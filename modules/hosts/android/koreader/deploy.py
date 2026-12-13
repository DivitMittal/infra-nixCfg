#!/usr/bin/env python3
"""Review or deploy the pinned KOReader bundle to one explicitly selected reader."""

import argparse
from datetime import datetime, timezone
import hashlib
from pathlib import Path, PurePosixPath
import shlex
import subprocess
import sys
import uuid


PACKAGE = "org.koreader.launcher"
# Startup patches mutate these files later; their original state is always backed up.
BACKUPS = ("settings.reader.lua", "settings/profiles.lua")


class Reader:
    def __init__(self, serial, root, adb_path="adb", *, prefix, managed, backups=(), name=None):
        self.serial = serial
        self.root = root
        self.adb_path = adb_path
        self.prefix = prefix
        self.name = name or prefix.upper()
        self.managed = tuple(managed)
        self.backups = BACKUPS + tuple(backups)
        self.manifest = f".{self.prefix}-manifest.sha256"
        if self.manifest not in self.managed:
            raise ValueError(f"managed paths must include the bundle manifest {self.manifest}")

    def check_payload(self, root):
        return self.shell("sh", "-c", 'cd "$1" && sha256sum -c "$2"', "sh", root, self.manifest, check=False)

    def adb(self, *args, check=True):
        return subprocess.run(
            [self.adb_path, "-s", self.serial, *args],
            check=check, text=True, capture_output=True,
        )

    def shell(self, *args, check=True):
        # adb shell joins its arguments remotely; quote each one explicitly.
        return self.adb("shell", shlex.join(args), check=check)

    def exists(self, path):
        result = self.shell("test", "-e", path, check=False)
        if result.returncode not in (0, 1):
            raise RuntimeError(f"Could not inspect reader path: {path}")
        return result.returncode == 0

    def preflight(self):
        if self.adb("get-state").stdout.strip() != "device":
            raise RuntimeError("Unlock the selected reader and authorize USB debugging.")
        if not self.shell("pm", "path", PACKAGE).stdout.startswith("package:"):
            raise RuntimeError("Install and launch the official GitHub KOReader APK first; F-Droid disables user patches.")
        for package in (PACKAGE, PACKAGE + ".fdroid"):
            process = self.shell("pidof", package, check=False)
            if process.stdout.strip():
                raise RuntimeError("Exit KOReader using its menu before deployment; unsaved settings must be flushed.")
            if process.returncode != 1:
                raise RuntimeError("Could not verify that KOReader is stopped.")
        if not self.exists(self.root + "/settings.reader.lua"):
            raise RuntimeError("KOReader data folder is not initialized. Launch once, grant storage access, then exit.")

    def verify_bundle(self, bundle):
        manifest = self.manifest
        expected = hashlib.sha256((bundle / manifest).read_bytes()).hexdigest()
        remote = self.shell("sha256sum", self.root + "/" + manifest, check=False)
        if remote.returncode != 0 or not remote.stdout.split():
            raise RuntimeError("Could not read the installed KOReader manifest; check ADB authorization and the data path.")
        if remote.stdout.split()[0] != expected:
            raise RuntimeError("The installed KOReader manifest differs from the chosen bundle.")
        result = self.check_payload(self.root)
        if result.returncode != 0:
            failed = [line for line in result.stdout.splitlines() if not line.endswith(": OK")]
            raise RuntimeError("KOReader payload checksum verification failed: " + ("; ".join(failed) or result.stderr.strip() or str(result.returncode)))

    def deploy(self, bundle):
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "-" + uuid.uuid4().hex[:8]
        backup = self.root + f"/.{self.prefix}-backups/" + stamp
        stage = self.root + f"/.{self.prefix}-stage-" + stamp
        self.shell("mkdir", "-p", stage, backup)
        print(f"Backup stays on the reader: {backup}", flush=True)
        for relative in self.backups:
            original = self.root + "/" + relative
            if self.exists(original):
                target = backup + "/" + relative
                self.shell("mkdir", "-p", str(PurePosixPath(target).parent))
                self.shell("cp", "-p", original, target)

        # Finish all transfers before replacing any managed paths.
        for relative in self.managed:
            target = stage + "/" + relative
            self.shell("mkdir", "-p", str(PurePosixPath(target).parent))
            self.adb("push", str(bundle / relative), target)
        self.shell("chmod", "-R", "u+rwX", stage)
        checks = self.check_payload(stage)
        if checks.returncode != 0:
            raise RuntimeError(f"Staged KOReader checksum verification failed: {checks.stdout.strip()} {checks.stderr.strip()}")

        replaced = []
        try:
            for relative in self.managed:
                target = self.root + "/" + relative
                old = backup + "/" + relative
                self.shell("mkdir", "-p", str(PurePosixPath(target).parent), str(PurePosixPath(old).parent))
                had_original = self.exists(target)
                if had_original:
                    self.shell("mv", target, old)
                replaced.append((relative, had_original))
                self.shell("mv", stage + "/" + relative, target)
        except (subprocess.CalledProcessError, RuntimeError) as error:
            # Roll back completed moves if the device is still reachable.
            failures = []
            for relative, had_original in reversed(replaced):
                target = self.root + "/" + relative
                try:
                    self.shell("rm", "-rf", target)
                    if had_original:
                        self.shell("mv", backup + "/" + relative, target)
                except subprocess.CalledProcessError:
                    failures.append(relative)
            detail = f" Manual recovery required for: {', '.join(failures)}." if failures else " Managed paths restored."
            raise RuntimeError(f"Deployment failed. Backup: {backup}.{detail}") from error
        self.shell("mkdir", "-p", self.root + "/exports")
        self.shell("rmdir", stage + "/patches", stage + "/settings", stage + "/news", stage + "/plugins", stage)
        print(f"Installed. Start the official KOReader app; {self.name} defaults apply at startup.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--prefix", required=True, help="Bundle prefix: the manifest is .PREFIX-manifest.sha256 and the flake package PREFIX-koreader")
    parser.add_argument("--name", help="Device name shown in messages (default: the prefix in capitals)")
    parser.add_argument("--managed", action="append", required=True, metavar="PATH", help="Bundle path that replaces the reader's copy (repeatable, in order)")
    parser.add_argument("--backup", action="append", default=[], metavar="PATH", help="Extra reader file to back up before deploying (repeatable)")
    parser.add_argument("--adb", default="adb", help="ADB executable (Windows adb.exe also works for verification from WSL)")
    parser.add_argument("--data-dir", choices=("/sdcard/koreader", "/storage/emulated/0/koreader"), default="/sdcard/koreader")
    parser.add_argument("--bundle", type=Path, help="Use an already-built bundle instead of invoking Nix")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--apply", action="store_true", help="Back up and install; the default only reviews")
    mode.add_argument("--verify", action="store_true", help="Check the installed manifest and payload without writing anything")
    args = parser.parse_args()
    reader = Reader(args.serial, args.data_dir, args.adb, prefix=args.prefix, managed=args.managed,
                    backups=args.backup, name=args.name)
    if not args.verify:
        reader.preflight()
    bundle = args.bundle
    if bundle is None:
        repo = Path(__file__).resolve().parents[4]
        output = subprocess.run(
            ["nix", "build", "--no-link", "--no-write-lock-file", "--print-out-paths", f"path:.#{reader.prefix}-koreader"],
            cwd=repo, check=True, text=True, capture_output=True,
        )
        bundle = Path(output.stdout.strip())
    for relative in reader.managed:
        if not (bundle / relative).exists():
            raise RuntimeError(f"Incomplete bundle: {relative}")
    if args.verify:
        reader.verify_bundle(bundle)
        print("Installed KOReader manifest and payload match the selected bundle.")
        return
    print(f"Reader: {args.serial}; data: {args.data_dir}; bundle: {bundle}")
    for relative in reader.managed:
        state = "replace (with backup)" if reader.exists(args.data_dir + "/" + relative) else "create"
        print(f"  {state}: {relative}")
    if args.apply:
        reader.deploy(bundle)
    else:
        print("Review only. Add --apply to deploy after checking the reader and paths.")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, subprocess.CalledProcessError) as error:
        print(f"KOReader deployment: {error}", file=sys.stderr)
        sys.exit(1)
