"""Plan the personal Datadog account with encrypted local state.

Keys are DD_API_KEY and DD_APP_KEY. Each may be the key itself, file:/path
to a plaintext file, or a path ending in .age (decrypted with age, never printed).
The state passphrase is TF_VAR_state_passphrase, at least 32 characters.
Decrypt secrets/homelab/datadog-tofu-passphrase.age for the one generated here.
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


def require_keys():
    api_key = credential("DD_API_KEY")
    app_key = credential("DD_APP_KEY")
    if not api_key or not app_key:
        raise RuntimeError("Supply DD_API_KEY and DD_APP_KEY (raw, file:, or an .age path)")
    os.environ["DD_API_KEY"] = api_key
    os.environ["DD_APP_KEY"] = app_key


def main():
    os.umask(0o077)
    mode = sys.argv[1] if len(sys.argv) > 1 else "plan"
    allowed = {"init", "validate", "plan", "show", "apply"}
    if mode not in allowed or len(sys.argv) > 2:
        raise RuntimeError("Usage: datadog-personal [init|validate|plan|show|apply]")
    if len(os.environ.get("TF_VAR_state_passphrase", "")) < 32:
        raise RuntimeError("Supply a persistent TF_VAR_state_passphrase of at least 32 characters")
    if mode != "init":
        require_keys()

    root = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local/state")))
    directory = root / "infra-nixCfg/tofu/datadog"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory.chmod(0o700)
    shutil.copyfile(os.environ["DATADOG_TF_CONFIG"], directory / "config.tf.json")
    if mode == "init":
        shutil.copyfile(os.environ["DATADOG_TF_LOCK"], directory / ".terraform.lock.hcl")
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
        print(f"datadog-personal: {error}", file=sys.stderr)
        raise SystemExit(1) from None
