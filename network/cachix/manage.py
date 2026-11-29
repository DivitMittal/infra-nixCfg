"""Adopt the existing personal Cachix cache with encrypted local state."""

import os
from pathlib import Path
import shutil
import subprocess
import sys


def main():
    os.umask(0o077)
    mode = sys.argv[1] if len(sys.argv) > 1 else "plan"
    allowed = {"init", "validate", "plan", "show", "apply"}
    if mode not in allowed or len(sys.argv) > 2:
        raise RuntimeError("Usage: cachix-personal [init|validate|plan|show|apply]")
    if len(os.environ.get("TF_VAR_state_passphrase", "")) < 32:
        raise RuntimeError("Supply a persistent TF_VAR_state_passphrase of at least 32 characters")
    if not os.environ.get("CACHIX_AUTH_TOKEN"):
        raise RuntimeError("Supply CACHIX_AUTH_TOKEN with Admin access to the existing cache")

    root = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local/state")))
    directory = root / "infra-nixCfg/tofu/cachix/divitmittal"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory.chmod(0o700)
    shutil.copyfile(os.environ["CACHIX_TF_CONFIG"], directory / "config.tf.json")
    if mode == "init":
        shutil.copyfile(os.environ["CACHIX_TF_LOCK"], directory / ".terraform.lock.hcl")
        subprocess.run(["tofu", "init"], cwd=directory, check=True)
        return
    if mode == "validate":
        subprocess.run(["tofu", "validate"], cwd=directory, check=True)
        return

    plan = directory / "reviewed.tfplan"
    if mode == "plan":
        plan.unlink(missing_ok=True)
        args = ["plan", "-out=" + str(plan)]
    elif mode == "apply":
        if not plan.is_file():
            raise RuntimeError("Run plan and review the saved plan before apply")
        args = ["apply", str(plan)]
    else:
        args = ["show", str(plan)]
    try:
        subprocess.run(["tofu", *args], cwd=directory, check=True)
    finally:
        if mode == "apply":
            plan.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(f"cachix-personal: {error}", file=sys.stderr)
        raise SystemExit(1) from None
