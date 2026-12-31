"""Exercise credential handling around the cloud VPS stacks."""

import importlib.util
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("cloud_manage", Path(__file__).with_name("manage.py"))
manage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(manage)


class CloudOperations(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        config = self.root / "config.json"
        config.write_text("{}")
        self.environment = patch.dict(os.environ, {
            "CLOUD_HOST": "VPS0",
            "HOME": str(self.root),
            "TF_VAR_oci_private_key": "PEM",
            "TOFU_CLI_CONFIG": "/cloud.tfrc",
            "TOFU_TF_CONFIG": str(config),
            "XDG_STATE_HOME": str(self.root),
        }, clear=True)
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.key = self.root / "infra-nixCfg/tofu/cloud-VPS0/oci-api-key.pem"

    def run_mode(self, *args, side_effect=None):
        with (
            patch.object(manage.sys, "argv", ["cloud", *args]),
            patch.object(manage.tofu_runner.subprocess, "run", side_effect=side_effect) as run,
        ):
            manage.main()
        return run

    def test_key_file_exists_only_while_tofu_runs(self):
        def check(command, cwd, env, check):
            self.assertEqual(self.key.read_text(), "PEM\n")
            self.assertEqual(self.key.stat().st_mode & 0o777, 0o600)
            self.assertEqual(env["TF_VAR_oci_private_key_path"], str(self.key))
            self.assertNotIn("TF_VAR_oci_private_key", env)
            self.assertEqual(env["TF_CLI_CONFIG_FILE"], "/cloud.tfrc")

        self.run_mode("plan", side_effect=check)
        self.assertFalse(self.key.exists())

    def test_key_file_is_removed_when_tofu_fails(self):
        with self.assertRaises(OSError):
            self.run_mode("plan", side_effect=OSError)
        self.assertFalse(self.key.exists())

    def test_missing_secret_stops_before_tofu(self):
        del os.environ["TF_VAR_oci_private_key"]
        with self.assertRaisesRegex(RuntimeError, "cloud/oci-api-key.age"):
            self.run_mode("plan")

    def test_apply_needs_a_reviewed_plan(self):
        with self.assertRaisesRegex(RuntimeError, "Run plan"):
            self.run_mode("apply")
        self.assertFalse(self.key.exists())

    def test_validate_needs_no_credentials(self):
        del os.environ["TF_VAR_oci_private_key"]
        self.assertEqual(self.run_mode("validate").call_args.args[0], ["tofu", "validate"])

    def test_ovh_credentials_stay_in_the_environment(self):
        os.environ["CLOUD_HOST"] = "VPS1"
        for name in manage.SECRETS["VPS1"]:
            os.environ["TF_VAR_" + name] = "value"
        env = self.run_mode("plan").call_args.kwargs["env"]
        self.assertNotIn("TF_VAR_oci_private_key_path", env)
        self.assertEqual(env["TF_VAR_ovh_consumer_key"], "value")


if __name__ == "__main__":
    unittest.main()
