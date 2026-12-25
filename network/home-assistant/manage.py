"""Operate the declarative Home Assistant OpenTofu stack with encrypted local state."""

import os
from pathlib import Path
import subprocess  # noqa: F401 - kept for unit-test patching
import sys


sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "_common"))
import tofu_runner  # noqa: E402


APP_NAME = "home-assistant-tf"
ALLOWED_MODES = set(tofu_runner.BASE_MODES)
DEFAULT_TOKEN_SECRET = "homelab/home-assistant-token.age"
DEFAULT_PASSPHRASE_SECRET = "homelab/home-assistant-state-passphrase.age"


def prepare_environment(mode):
    env = dict(os.environ)

    env["TF_VAR_state_passphrase"] = tofu_runner.require_state_passphrase(
        env_names=("TF_VAR_state_passphrase", "HA_STATE_PASSPHRASE"),
        file_env_name="HA_STATE_PASSPHRASE_FILE",
        default_relative_secret=DEFAULT_PASSPHRASE_SECRET,
        identity_env="HA_AGE_IDENTITY",
        message=(
            "Supply TF_VAR_state_passphrase (or HA_STATE_PASSPHRASE / HA_STATE_PASSPHRASE_FILE) "
            "with at least 32 characters; retain it for state recovery"
        ),
    )

    ha_url = (
        os.environ.get("TF_VAR_ha_url", "").strip()
        or os.environ.get("HA_URL", "").strip()
        or os.environ.get("HOMEASSISTANT_URL", "").strip()
    )
    if ha_url:
        env["TF_VAR_ha_url"] = ha_url

    token = tofu_runner.resolve_secret(
        env_names=("TF_VAR_ha_token", "HA_TOKEN", "HOMEASSISTANT_TOKEN"),
        file_env_name="HA_TOKEN_FILE",
        default_relative_secret=DEFAULT_TOKEN_SECRET,
        identity_env="HA_AGE_IDENTITY",
    )
    if mode in {"plan", "apply", "import"} and not token:
        raise RuntimeError(
            "Supply HA_TOKEN (or TF_VAR_ha_token / HOMEASSISTANT_TOKEN / HA_TOKEN_FILE)"
        )
    if token:
        env["TF_VAR_ha_token"] = token

    return env


def main(argv=None):
    os.umask(0o077)
    args = list(sys.argv[1:] if argv is None else argv)
    mode = args[0] if args else "plan"
    extra_args = args[1:]
    if mode not in ALLOWED_MODES:
        raise RuntimeError(
            f"Usage: {APP_NAME} [init|validate|plan|show|apply|import <address> <id>]"
        )

    env = prepare_environment(mode)
    directory = tofu_runner.state_directory("home-assistant")
    tofu_runner.migrate_legacy_state_dir(directory, "infra-nixCfg/home-assistant")
    tofu_runner.run_tofu_lifecycle(APP_NAME, directory, mode, extra_args, env)


if __name__ == "__main__":
    tofu_runner.run_cli(main, APP_NAME)
