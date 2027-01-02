#!/usr/bin/env python3
"""Materialize a Nix asset manifest from Aqua's generated SHA-256 lockfile."""

import argparse
import base64
import json
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.parse import quote


def json_text(value):
    return json.dumps(value, indent=2, sort_keys=True) + "\n"


def component(value):
    return isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._+-]*", value) is not None


def require_object(value, name):
    if not isinstance(value, dict):
        raise ValueError(f"{name} must be a JSON object")
    return value


def require_string(value, name):
    if not isinstance(value, str) or not value:
        raise ValueError(f"{name} must be a nonempty string")
    return value


def materialize(spec, lock):
    require_object(spec, "spec")
    require_object(lock, "lockfile")
    checksums = lock["checksums"]
    if not isinstance(checksums, list) or not all(isinstance(row, dict) for row in checksums):
        raise ValueError("lockfile checksums must be a list of objects")
    package = require_string(spec["package"], "package")
    tag = require_string(spec["tag"], "tag")
    prefix = f"github_release/github.com/{package}/{tag}/"
    platforms = {}
    for system, entry in require_object(spec["platforms"], "platforms").items():
        require_object(entry, f"{system} platform")
        asset = require_string(entry["asset"], f"{system} asset")
        fmt = require_string(entry["format"], f"{system} format")
        if not component(asset) or fmt not in ("raw", "tar.gz"):
            raise ValueError(f"{system}: expected a raw or tar.gz release asset")
        matches = [row for row in checksums if row.get("id") == prefix + asset]
        if len(matches) != 1:
            raise ValueError(f"{system}: expected exactly one Aqua checksum for {prefix + asset}")
        row = matches[0]
        if row.get("algorithm") != "sha256" or not isinstance(row.get("checksum"), str) or not re.fullmatch(r"[0-9a-fA-F]{64}", row["checksum"]):
            raise ValueError(f"{system}: expected a valid SHA-256 checksum")
        digest = base64.b64encode(bytes.fromhex(row["checksum"])).decode("ascii")
        platforms[system] = {
            "format": fmt,
            "hash": "sha256-" + digest,
            "url": f"https://github.com/{package}/releases/download/{quote(tag, safe='')}/{quote(asset, safe='')}",
        }
        if fmt == "tar.gz":
            executable = require_string(entry["executable"], f"{system} executable")
            if not re.fullmatch(r"[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*", executable) or any(
                part in (".", "..") for part in executable.split("/")
            ):
                raise ValueError(f"{system}: executable must be a relative archive path without dot components")
            platforms[system]["executable"] = executable
    if not platforms:
        raise ValueError("at least one target platform is required")
    return {
        "schemaVersion": 1,
        "pname": spec["pname"],
        "version": spec["version"],
        "aqua": {key: spec[key] for key in ("package", "registryRef", "tag")},
        "platforms": platforms,
    }


def update(spec, aqua):
    require_object(spec, "spec")
    package = require_string(spec["package"], "package").split("/")
    if len(package) != 2 or not all(component(part) for part in package):
        raise ValueError("package must be a GitHub owner/repo")
    if not isinstance(spec["pname"], str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", spec["pname"]):
        raise ValueError("invalid executable name")
    if not all(component(spec[key]) for key in ("registryRef", "tag", "version")):
        raise ValueError("registryRef, tag and version must be nonempty release/ref components")

    config = {
        "registries": [{"type": "standard", "ref": spec["registryRef"]}],
        "packages": [{"name": f'{spec["package"]}@{spec["tag"]}'}],
        "checksum": {"enabled": True, "require_checksum": True},
    }
    with tempfile.TemporaryDirectory(prefix="aqua-nix-") as directory:
        config_path = Path(directory) / "aqua.yaml"
        config_path.write_text(json_text(config), encoding="utf-8")
        subprocess.run([aqua, "--config", str(config_path), "update-checksum"], cwd=directory, check=True)
        lock = json.loads((Path(directory) / "aqua-checksums.json").read_text(encoding="utf-8"))
    return materialize(spec, lock)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("spec", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--aqua", default="aqua", help="Aqua executable (on PATH or absolute path)")
    args = parser.parse_args()
    try:
        spec = json.loads(args.spec.read_text(encoding="utf-8"))
        text = json_text(update(spec, args.aqua))
        args.output.write_bytes(text.encode("utf-8"))
    except (KeyError, TypeError, ValueError, OSError, subprocess.CalledProcessError) as exc:
        parser.exit(1, f"update-aqua-manifest: {exc}\n")


if __name__ == "__main__":
    main()
