"""Plan the personal Sentry project with encrypted local state.

SENTRY_AUTH_TOKEN may be the token itself, file:/path, or an .age path.
TF_VAR_sentry_organization and TF_VAR_sentry_team are the grant's slugs.
"""

import os
from pathlib import Path
import shutil
import subprocess
import sys


def credential(name):
    value = os.environ.get(name, "").strip()
    if value.startswith("file:"):
        return Path(value[5:]).read_text().strip()
    if value.endswith(".age") and Path(value).is_file():
        identity = os.environ.get("AGENIX_IDENTITY", str(Path.home() / ".ssh/agenix/id_mlkem"))
        result = subprocess.run(
            ["age", "-d", "-i", identity, value],
            capture_output=True,
            check=False,
        )
        if result.returncode:
            raise RuntimeError(f"Cannot decrypt {name}; command output withheld")
        return result.stdout.decode().strip()
    return value


def main():
    os.umask(0o077)
    mode = sys.argv[1] if len(sys.argv) > 1 else "plan"
    allowed = {"init", "validate", "plan", "show", "apply"}
    if mode not in allowed or len(sys.argv) > 2:
        raise RuntimeError("Usage: sentry-personal [init|validate|plan|show|apply]")
    if len(os.environ.get("TF_VAR_state_passphrase", "")) < 32:
        raise RuntimeError("Supply a persistent TF_VAR_state_passphrase of at least 32 characters")
    if not os.environ.get("TF_VAR_sentry_organization") or not os.environ.get("TF_VAR_sentry_team"):
        raise RuntimeError("Set TF_VAR_sentry_organization and TF_VAR_sentry_team")
    if mode != "init":
        token = credential("SENTRY_AUTH_TOKEN")
        if not token:
            raise RuntimeError("Supply SENTRY_AUTH_TOKEN (raw, file:, or an .age path)")
        os.environ["SENTRY_AUTH_TOKEN"] = token

    root = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local/state")))
    directory = root / "infra-nixCfg/tofu/sentry"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory.chmod(0o700)
    shutil.copyfile(os.environ["SENTRY_TF_CONFIG"], directory / "config.tf.json")
    if mode == "init":
        shutil.copyfile(os.environ["SENTRY_TF_LOCK"], directory / ".terraform.lock.hcl")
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
        print(f"sentry-personal: {error}", file=sys.stderr)
        raise SystemExit(1) from None
