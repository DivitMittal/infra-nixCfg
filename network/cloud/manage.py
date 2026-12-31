"""Commission one cloud VPS (CLOUD_HOST) from its Terranix config in hosts/cloud."""

import contextlib
import os
from pathlib import Path
import sys


sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "_common"))
import tofu_runner  # noqa: E402


# Terraform variable -> age file under the secrets repo's secrets/ directory.
SECRETS = {
    "VPS0": {"oci_private_key": "cloud/oci-api-key.age"},
    "VPS1": {
        "ovh_application_key": "cloud/ovh-application-key.age",
        "ovh_application_secret": "cloud/ovh-application-secret.age",
        "ovh_consumer_key": "cloud/ovh-consumer-key.age",
    },
}
ALLOWED_MODES = ("validate", "plan", "show", "apply", "import")
CREDENTIAL_MODES = {"plan", "apply", "import"}
IDENTITY_ENV = "CLOUD_AGE_IDENTITY"


def resolve(variable, relative_secret):
    value = tofu_runner.resolve_secret(
        env_names=("TF_VAR_" + variable,),
        file_env_name=variable.upper() + "_FILE",
        default_relative_secret=relative_secret,
        identity_env=IDENTITY_ENV,
    )
    if not value:
        raise RuntimeError(f"Missing secrets/{relative_secret} in the secrets repo")
    return value


@contextlib.contextmanager
def oci_key_file(directory, key):
    """Expose the OCI signing key as a file for the duration of one command.

    The path is fixed because a saved plan records it and apply reuses it. The
    provider rejects signatures from an inline key that lost its final newline.
    """
    path = directory / "oci-api-key.pem"
    path.unlink(missing_ok=True)
    try:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "w") as out:
            out.write(key + "\n")
        yield path
    finally:
        path.unlink(missing_ok=True)


def main():
    os.umask(0o077)
    host = os.environ.get("CLOUD_HOST", "")
    if host not in SECRETS:
        raise RuntimeError("CLOUD_HOST must be one of: " + ", ".join(sorted(SECRETS)))
    app_name = "cloud-" + host
    args = sys.argv[1:]
    mode = args[0] if args else "plan"
    if mode == "init":
        raise RuntimeError("dev_overrides loads the nixpkgs provider directly; init is not needed")
    if mode not in ALLOWED_MODES:
        raise RuntimeError(f"Usage: {app_name} [{'|'.join(ALLOWED_MODES)}]")

    env = dict(os.environ)
    cli_config = os.environ.get("TOFU_CLI_CONFIG", "").strip()
    if not cli_config:
        raise RuntimeError("TOFU_CLI_CONFIG is not set")
    env["TF_CLI_CONFIG_FILE"] = cli_config

    secrets = {}
    if mode in CREDENTIAL_MODES:
        secrets = {name: resolve(name, path) for name, path in SECRETS[host].items()}

    directory = tofu_runner.state_directory(app_name)
    tofu_runner.migrate_legacy_state_dir(directory, "infra-nixcfg/terraform/" + app_name)
    tofu_runner.ensure_state_dir(directory)

    key = secrets.pop("oci_private_key", None)
    env.pop("TF_VAR_oci_private_key", None)
    env.update({"TF_VAR_" + name: value for name, value in secrets.items()})
    with contextlib.ExitStack() as stack:
        if key:
            env["TF_VAR_oci_private_key_path"] = str(
                stack.enter_context(oci_key_file(directory, key))
            )
        tofu_runner.run_tofu_lifecycle(app_name, directory, mode, args[1:], env, require_lock=False)


if __name__ == "__main__":
    tofu_runner.run_cli(main, "cloud-" + os.environ.get("CLOUD_HOST", "VPS"))
