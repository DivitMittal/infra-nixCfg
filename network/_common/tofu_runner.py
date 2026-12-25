"""Shared OpenTofu + age runner for Terranix stacks in network/."""

import os
from pathlib import Path
import shutil
import subprocess
import sys


BASE_MODES = ("init", "validate", "plan", "show", "apply", "import")


def default_age_identity():
    agenix_dir = Path.home() / ".ssh/agenix"
    for name in ("id_mlkem", "id_ed25519"):
        candidate = agenix_dir / name
        if candidate.is_file():
            return candidate
    return agenix_dir / "id_mlkem"


def age_identity(env_name=None):
    if env_name:
        configured = os.environ.get(env_name, "").strip()
        if configured:
            return Path(configured)
    return default_age_identity()


def decrypt_age_file(path, identity_env=None):
    identity = age_identity(identity_env)
    if not identity.is_file():
        raise RuntimeError(f"Missing agenix identity at {identity}")
    result = subprocess.run(
        ["age", "--decrypt", "-i", str(identity), str(path)],
        capture_output=True,
        check=False,
    )
    if result.returncode:
        raise RuntimeError(f"Failed to decrypt {path.name}; command output withheld")
    return result.stdout.decode().strip()


def read_secret_path(path, identity_env=None):
    target = Path(path)
    if not target.is_file():
        raise RuntimeError(f"Secret file not found: {target}")
    if target.suffix == ".age":
        return decrypt_age_file(target, identity_env=identity_env)
    return target.read_text().strip()


def resolve_secret(
    env_names=(),
    file_env_name=None,
    default_relative_secret=None,
    secrets_root_env="TOFU_SECRETS_ROOT",
    identity_env=None,
):
    for name in env_names:
        value = os.environ.get(name, "").strip()
        if not value:
            continue
        if value.startswith("file:"):
            return read_secret_path(value[5:], identity_env=identity_env)
        return value

    if file_env_name:
        explicit_file = os.environ.get(file_env_name, "").strip()
        if explicit_file:
            return read_secret_path(explicit_file, identity_env=identity_env)

    if default_relative_secret:
        secrets_root = os.environ.get(secrets_root_env, "").strip()
        if secrets_root:
            candidate = Path(secrets_root) / default_relative_secret
            if candidate.is_file():
                return read_secret_path(candidate, identity_env=identity_env)

    return ""


def state_directory(*parts):
    root = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local/state")))
    return root.joinpath("infra-nixCfg/tofu", *parts)


def migrate_legacy_state_dir(target, legacy_relpath):
    """Move a legacy state dir under XDG_STATE_HOME into target once, never overwriting."""
    if target.exists():
        return False
    root = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local/state")))
    legacy = root / legacy_relpath
    if not legacy.is_dir():
        return False
    target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    shutil.move(str(legacy), str(target))
    target.chmod(0o700)
    print(f"Migrated legacy state dir {legacy} -> {target}", file=sys.stderr)
    return True


def require_state_passphrase(
    env_names=("TF_VAR_state_passphrase",),
    file_env_name=None,
    default_relative_secret=None,
    secrets_root_env="TOFU_SECRETS_ROOT",
    identity_env=None,
    message="Supply TF_VAR_state_passphrase with at least 32 characters; retain it for state recovery",
):
    passphrase = resolve_secret(
        env_names=env_names,
        file_env_name=file_env_name,
        default_relative_secret=default_relative_secret,
        secrets_root_env=secrets_root_env,
        identity_env=identity_env,
    )
    if len(passphrase) < 32:
        raise RuntimeError(message)
    return passphrase


def ensure_state_dir(directory):
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory.chmod(0o700)
    return directory


def stage_config(directory, mode, require_lock=True):
    config_src = os.environ.get("TOFU_TF_CONFIG", "").strip()
    if not config_src:
        raise RuntimeError("TOFU_TF_CONFIG is not set")
    shutil.copyfile(config_src, directory / "config.tf.json")

    if mode == "init" and require_lock:
        lock_src = os.environ.get("TOFU_TF_LOCK", "").strip()
        if not lock_src:
            raise RuntimeError("TOFU_TF_LOCK is not set")
        shutil.copyfile(lock_src, directory / ".terraform.lock.hcl")


def build_tofu_command(app_name, mode, extra_args, plan_path):
    if mode == "init":
        if extra_args:
            raise RuntimeError(f"Usage: {app_name} init")
        return ["tofu", "init"]
    if mode == "validate":
        if extra_args:
            raise RuntimeError(f"Usage: {app_name} validate")
        return ["tofu", "validate"]
    if mode == "plan":
        return ["tofu", "plan", "-out=" + str(plan_path), *extra_args]
    if mode == "show":
        if extra_args:
            raise RuntimeError(f"Usage: {app_name} show")
        if not plan_path.is_file():
            raise RuntimeError("Run plan before show")
        return ["tofu", "show", str(plan_path)]
    if mode == "apply":
        if extra_args:
            raise RuntimeError(f"Usage: {app_name} apply")
        if not plan_path.is_file():
            raise RuntimeError("Run plan and review the saved plan before apply")
        return ["tofu", "apply", str(plan_path)]
    if mode == "import":
        if len(extra_args) != 2:
            raise RuntimeError(f"Usage: {app_name} import <resource_address> <id>")
        return ["tofu", "import", extra_args[0], extra_args[1]]
    raise RuntimeError(f"Unsupported mode: {mode}")


def run_tofu_lifecycle(app_name, directory, mode, extra_args, env, require_lock=True):
    ensure_state_dir(directory)
    stage_config(directory, mode, require_lock=require_lock)

    plan_path = directory / "reviewed.tfplan"
    if mode == "plan":
        # Remove an older plan so a failed plan cannot leave an applicable artifact.
        plan_path.unlink(missing_ok=True)

    command = build_tofu_command(app_name, mode, extra_args, plan_path)
    try:
        subprocess.run(command, cwd=directory, env=env, check=True)
    finally:
        if mode == "apply":
            plan_path.unlink(missing_ok=True)


def run_cli(entry, app_name, caught_errors=()):
    error_types = (
        OSError,
        RuntimeError,
        ValueError,
        KeyError,
        subprocess.CalledProcessError,
        *caught_errors,
    )
    try:
        entry()
    except error_types as error:
        print(f"{app_name}: {error}", file=sys.stderr)
        raise SystemExit(1) from None
