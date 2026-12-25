"""Manage the S1 TP-Link Easy Smart switch via OpenTofu with dev_overrides."""

import os
from pathlib import Path
import sys


sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "_common"))
import tofu_runner  # noqa: E402


APP_NAME = "switch-S1"
ALLOWED_MODES = {"validate", "plan", "show", "apply", "import"}
DEFAULT_PASSWORD_SECRET = "network/S1.age"


def main():
    os.umask(0o077)
    args = sys.argv[1:]
    mode = args[0] if args else "plan"
    extra_args = args[1:]
    if mode == "init":
        raise RuntimeError("dev_overrides loads the patched provider directly; init is not needed")
    if mode not in ALLOWED_MODES:
        raise RuntimeError(f"Usage: {APP_NAME} [validate|plan|show|apply|import <address> <id>]")

    env = dict(os.environ)
    cli_config = os.environ.get("TOFU_CLI_CONFIG", "").strip()
    if not cli_config:
        raise RuntimeError("TOFU_CLI_CONFIG is not set")
    env["TF_CLI_CONFIG_FILE"] = cli_config

    password = tofu_runner.resolve_secret(
        env_names=("TF_VAR_switch_s1_password", "SWITCH_S1_PASSWORD"),
        file_env_name="SWITCH_S1_PASSWORD_FILE",
        default_relative_secret=DEFAULT_PASSWORD_SECRET,
        identity_env="SWITCH_S1_AGE_IDENTITY",
    )
    if mode in {"plan", "apply", "import"} and not password:
        raise RuntimeError(
            "Supply TF_VAR_switch_s1_password (or SWITCH_S1_PASSWORD / SWITCH_S1_PASSWORD_FILE)"
        )
    if password:
        env["TF_VAR_switch_s1_password"] = password

    directory = tofu_runner.state_directory("switch-S1")
    tofu_runner.migrate_legacy_state_dir(directory, "os-nixcfg/terraform/switch-S1")
    tofu_runner.run_tofu_lifecycle(APP_NAME, directory, mode, extra_args, env, require_lock=False)


if __name__ == "__main__":
    tofu_runner.run_cli(main, APP_NAME)
