"""Adopt the existing personal Cachix cache with encrypted local state."""

import os
from pathlib import Path
import sys


sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "_common"))
import tofu_runner  # noqa: E402


APP_NAME = "cachix-personal"
ALLOWED_MODES = {"init", "validate", "plan", "show", "apply"}


def main():
    os.umask(0o077)
    mode = sys.argv[1] if len(sys.argv) > 1 else "plan"
    if mode not in ALLOWED_MODES or len(sys.argv) > 2:
        raise RuntimeError(f"Usage: {APP_NAME} [init|validate|plan|show|apply]")

    tofu_runner.require_state_passphrase(
        message="Supply a persistent TF_VAR_state_passphrase of at least 32 characters"
    )
    if not os.environ.get("CACHIX_AUTH_TOKEN"):
        raise RuntimeError("Supply CACHIX_AUTH_TOKEN with Admin access to the existing cache")

    directory = tofu_runner.state_directory("cachix", "divitmittal")
    tofu_runner.run_tofu_lifecycle(APP_NAME, directory, mode, [], dict(os.environ))


if __name__ == "__main__":
    tofu_runner.run_cli(main, APP_NAME)
