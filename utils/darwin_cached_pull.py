#!/usr/bin/env python3
"""Fetch an exact successful CI deployment from the signed private cache."""

import argparse
import json
import os
from pathlib import Path
import platform
import re
import shlex
import subprocess
import tempfile


REPOSITORY = "DivitMittal/infra-nixCfg"
DEFAULT_CACHE = os.environ.get("DARWIN_CACHE_URL", "http://192.168.2.8:8080/darwin")
DEFAULT_PUBLIC_KEY = os.environ.get(
    "DARWIN_CACHE_PUBLIC_KEY",
    "darwin:M23zZ3tCyh8PKSIwtRe5mrTYja5qChQAWJL6IquQTEk=",
)


def default_netrc():
    xdg_config = os.environ.get("XDG_CONFIG_HOME")
    base = Path(xdg_config) if xdg_config else Path.home() / ".config"
    return base / "nix/darwin-cache.netrc"


def pull(run, target, cache, public_key, netrc):
    expected_arch = {"L1": "x86_64", "ASL1": "arm64"}[target]
    if platform.system() != "Darwin" or platform.machine() != expected_arch:
        raise RuntimeError(f"{target} requires a native {expected_arch} Mac")
    if not netrc.is_file() or not os.access(netrc, os.R_OK):
        raise RuntimeError(
            f"Readable netrc credential not found at {netrc}; "
            "activate common/home/darwin-cache.nix or pass --netrc"
        )
    metadata = json.loads(
        subprocess.check_output(
            [
                "gh",
                "run",
                "view",
                str(run),
                "--repo",
                REPOSITORY,
                "--json",
                "conclusion,headSha,workflowName",
            ]
        )
    )
    if metadata["conclusion"] != "success":
        raise RuntimeError("The deployment workflow must finish successfully first")
    if metadata["workflowName"] != ".github/workflows/darwin-offload.yml":
        raise RuntimeError("Run is not the Darwin offload workflow")
    revision = metadata["headSha"]
    if not re.fullmatch(r"[a-f0-9]{40}", revision):
        raise RuntimeError("Unexpected source revision")
    with tempfile.TemporaryDirectory(prefix="darwin-deployment-") as temporary:
        directory = Path(temporary)
        subprocess.run(
            [
                "gh",
                "run",
                "download",
                str(run),
                "--repo",
                REPOSITORY,
                "--name",
                f"darwin-{target}-{revision}",
                "--dir",
                str(directory),
            ],
            check=True,
        )
        if (directory / "source-revision.txt").read_text().strip() != revision:
            raise RuntimeError("Artifact revision differs from the workflow revision")
        if (directory / "deployment.nar.zst.age").exists():
            raise RuntimeError(
                "This run used encrypted artifact fallback; see docs/homelab-build-cache.md"
            )
        paths = (directory / "deployment-paths.txt").read_text().splitlines()
        if len(paths) != 2 or any(
            not re.fullmatch(r"/nix/store/[a-z0-9]{32}-[^/\s]+", path) for path in paths
        ):
            raise RuntimeError("Expected exactly two deployment store paths")
        # Attic filters dependencies already available from upstream caches.
        # Use normal substitution so those dependencies can come from nixos.org;
        # disallow both local and remote builds to keep this a download operation.
        subprocess.run(
            [
                "nix-store",
                "--realise",
                "--max-jobs",
                "0",
                "--option",
                "builders",
                "",
                "--option",
                "extra-substituters",
                cache,
                "--option",
                "require-sigs",
                "true",
                "--option",
                "extra-trusted-public-keys",
                public_key,
                "--option",
                "netrc-file",
                str(netrc),
                *paths,
            ],
            check=True,
        )
        if any(not (Path(path) / "activate").is_file() for path in paths):
            raise RuntimeError(
                "Downloaded outputs do not contain both activation scripts"
            )
    print(f"Downloaded {target} system and home closures from {revision}.")
    print("Activate the system:")
    print(
        shlex.join(
            ["sudo", "nix-env", "--profile", "/nix/var/nix/profiles/system", "--set", paths[0]]
        )
    )
    print(shlex.join(["sudo", paths[0] + "/activate"]))
    print("Activate Home Manager:")
    print(shlex.join([paths[1] + "/activate"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "run", type=int, help="Successful darwin-offload GitHub Actions run ID"
    )
    parser.add_argument("--target", choices=["L1", "ASL1"], default="L1")
    parser.add_argument("--cache", default=DEFAULT_CACHE)
    parser.add_argument("--public-key", default=DEFAULT_PUBLIC_KEY)
    parser.add_argument("--netrc", type=Path, default=default_netrc())
    args = parser.parse_args()
    try:
        pull(args.run, args.target, args.cache, args.public_key, args.netrc)
    except (
        RuntimeError,
        OSError,
        ValueError,
        KeyError,
        subprocess.CalledProcessError,
    ) as error:
        parser.exit(1, f"darwin_cached_pull: {error}\n")


if __name__ == "__main__":
    main()
