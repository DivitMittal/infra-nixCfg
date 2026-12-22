"""Operate the declarative Home Assistant OpenTofu stack with encrypted local state."""

import os
from pathlib import Path
import shutil
import subprocess
import sys


ALLOWED_MODES = {"init", "validate", "plan", "show", "apply", "import"}
DEFAULT_TOKEN_SECRET = "homelab/home-assistant-token.age"
DEFAULT_PASSPHRASE_SECRET = "homelab/home-assistant-state-passphrase.age"


def age_identity():
    configured = os.environ.get("HA_AGE_IDENTITY", "").strip()
    if configured:
        return Path(configured)
    return Path.home() / ".ssh/agenix/id_ed25519"


def decrypt_age_file(path):
    identity = age_identity()
    if not identity.is_file():
        raise RuntimeError(f"Missing agenix identity at {identity}")
    result = subprocess.run(
        ["rage", "--decrypt", "-i", str(identity), str(path)],
        capture_output=True,
        check=False,
    )
    if result.returncode:
        raise RuntimeError(f"Failed to decrypt {path.name}; command output withheld")
    return result.stdout.decode().strip()


def read_secret_path(path):
    target = Path(path)
    if not target.is_file():
        raise RuntimeError(f"Secret file not found: {target}")
    if target.suffix == ".age":
        return decrypt_age_file(target)
    return target.read_text().strip()


def resolve_secret(env_names, file_env_name, default_relative_secret):
    for name in env_names:
        value = os.environ.get(name, "").strip()
        if not value:
            continue
        if value.startswith("file:"):
            return read_secret_path(value[5:])
        return value

    explicit_file = os.environ.get(file_env_name, "").strip()
    if explicit_file:
        return read_secret_path(explicit_file)

    secrets_root = os.environ.get("HA_SECRETS_ROOT", "").strip()
    if secrets_root:
        candidate = Path(secrets_root) / default_relative_secret
        if candidate.is_file():
            return read_secret_path(candidate)

    return ""


def state_directory():
    root = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local/state")))
    return root / "infra-nixCfg/home-assistant"


def prepare_environment(mode):
    env = dict(os.environ)

    passphrase = resolve_secret(
        ("TF_VAR_state_passphrase", "HA_STATE_PASSPHRASE"),
        "HA_STATE_PASSPHRASE_FILE",
        DEFAULT_PASSPHRASE_SECRET,
    )
    if len(passphrase) < 32:
        raise RuntimeError(
            "Supply TF_VAR_state_passphrase (or HA_STATE_PASSPHRASE / HA_STATE_PASSPHRASE_FILE) "
            "with at least 32 characters; retain it for state recovery"
        )
    env["TF_VAR_state_passphrase"] = passphrase

    ha_url = (
        os.environ.get("TF_VAR_ha_url", "").strip()
        or os.environ.get("HA_URL", "").strip()
        or os.environ.get("HOMEASSISTANT_URL", "").strip()
    )
    if ha_url:
        env["TF_VAR_ha_url"] = ha_url

    token = resolve_secret(
        ("TF_VAR_ha_token", "HA_TOKEN", "HOMEASSISTANT_TOKEN"),
        "HA_TOKEN_FILE",
        DEFAULT_TOKEN_SECRET,
    )
    if mode in {"plan", "apply", "import"}:
        if not token:
            raise RuntimeError(
                "Supply HA_TOKEN (or TF_VAR_ha_token / HOMEASSISTANT_TOKEN / HA_TOKEN_FILE)"
            )
        env["TF_VAR_ha_token"] = token
    elif token:
        env["TF_VAR_ha_token"] = token

    return env


def build_tofu_command(mode, extra_args, plan_path):
    if mode == "init":
        if extra_args:
            raise RuntimeError("Usage: home-assistant-tf init")
        return ["tofu", "init"]
    if mode == "validate":
        if extra_args:
            raise RuntimeError("Usage: home-assistant-tf validate")
        return ["tofu", "validate"]
    if mode == "plan":
        return ["tofu", "plan", "-out=" + str(plan_path), *extra_args]
    if mode == "show":
        if extra_args:
            raise RuntimeError("Usage: home-assistant-tf show")
        if not plan_path.is_file():
            raise RuntimeError("Run plan before show")
        return ["tofu", "show", str(plan_path)]
    if mode == "apply":
        if extra_args:
            raise RuntimeError("Usage: home-assistant-tf apply")
        if not plan_path.is_file():
            raise RuntimeError("Run plan and review the saved plan before apply")
        return ["tofu", "apply", str(plan_path)]
    if mode == "import":
        if len(extra_args) != 2:
            raise RuntimeError("Usage: home-assistant-tf import <resource_address> <id>")
        return ["tofu", "import", extra_args[0], extra_args[1]]
    raise RuntimeError(f"Unsupported mode: {mode}")


def main(argv=None):
    os.umask(0o077)
    args = list(sys.argv[1:] if argv is None else argv)
    mode = args[0] if args else "plan"
    extra_args = args[1:]
    if mode not in ALLOWED_MODES:
        raise RuntimeError(
            "Usage: home-assistant-tf [init|validate|plan|show|apply|import <address> <id>]"
        )

    env = prepare_environment(mode)

    directory = state_directory()
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory.chmod(0o700)

    config_src = os.environ.get("HA_TF_CONFIG", "").strip()
    if not config_src:
        raise RuntimeError("HA_TF_CONFIG is not set")
    shutil.copyfile(config_src, directory / "config.tf.json")

    if mode == "init":
        lock_src = os.environ.get("HA_TF_LOCK", "").strip()
        if not lock_src:
            raise RuntimeError("HA_TF_LOCK is not set")
        shutil.copyfile(lock_src, directory / ".terraform.lock.hcl")

    plan = directory / "reviewed.tfplan"
    if mode == "plan":
        # Remove an older plan so a failed plan cannot leave an applicable artifact.
        plan.unlink(missing_ok=True)

    command = build_tofu_command(mode, extra_args, plan)
    try:
        subprocess.run(command, cwd=directory, env=env, check=True)
    finally:
        if mode == "apply":
            plan.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f"home-assistant-tf: {error}", file=sys.stderr)
        raise SystemExit(1) from None
