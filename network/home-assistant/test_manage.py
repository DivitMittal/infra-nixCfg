"""Unit tests for the Home Assistant OpenTofu wrapper CLI."""

import contextlib
import importlib.util
import io
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch


spec = importlib.util.spec_from_file_location("ha_manage", Path(__file__).with_name("manage.py"))
manage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(manage)


class HomeAssistantOperations(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.configuration = self.root / "config.tf.json"
        self.configuration.write_text('{"terraform": {}}')
        self.lockfile = self.root / ".terraform.lock.hcl"
        self.lockfile.write_text("# lockfile\n")
        self.identity = self.root / "id_ed25519"
        self.identity.write_text("dummy-identity")
        self.environment = patch.dict(
            os.environ,
            {
                "TF_VAR_state_passphrase": "test-passphrase-is-at-least-32-characters",
                "HA_TOKEN": "test-long-lived-access-token",
                "XDG_STATE_HOME": str(self.root / "state"),
                "TOFU_TF_CONFIG": str(self.configuration),
                "TOFU_TF_LOCK": str(self.lockfile),
                "HA_AGE_IDENTITY": str(self.identity),
            },
            clear=True,
        )
        self.environment.start()
        self.addCleanup(self.environment.stop)

    def state_dir(self):
        return self.root / "state/infra-nixCfg/tofu/home-assistant"

    def test_init_renders_config_and_lock_in_private_state_dir(self):
        calls = []

        def fake_run(cmd, **kwargs):
            calls.append((cmd, kwargs))
            return subprocess.CompletedProcess(cmd, 0)

        with patch.object(manage.subprocess, "run", side_effect=fake_run):
            manage.main(["init"])

        state = self.state_dir()
        self.assertEqual(state.stat().st_mode & 0o777, 0o700)
        self.assertEqual((state / "config.tf.json").read_text(), '{"terraform": {}}')
        self.assertEqual((state / ".terraform.lock.hcl").read_text(), "# lockfile\n")
        self.assertEqual(calls[0][0], ["tofu", "init"])
        self.assertEqual(calls[0][1]["cwd"], state)

    def test_validate_does_not_require_ha_token(self):
        del os.environ["HA_TOKEN"]
        with patch.object(manage.subprocess, "run") as run:
            manage.main(["validate"])
        run.assert_called_once()
        self.assertEqual(run.call_args.args[0], ["tofu", "validate"])
        self.assertNotIn("TF_VAR_ha_token", run.call_args.kwargs["env"])

    def test_short_passphrase_rejected_before_creating_state(self):
        os.environ["TF_VAR_state_passphrase"] = "too-short"
        with self.assertRaisesRegex(RuntimeError, "32 characters"):
            manage.main(["init"])
        self.assertFalse(self.state_dir().exists())

    def test_plan_requires_token_and_passes_extra_args(self):
        del os.environ["HA_TOKEN"]
        with self.assertRaisesRegex(RuntimeError, "HA_TOKEN"):
            manage.main(["plan"])

        os.environ["HA_TOKEN"] = "secret-token-value"
        os.environ["HA_URL"] = "http://192.168.2.3:8123"
        with patch.object(manage.subprocess, "run") as run:
            manage.main(["plan", "-var-file=/tmp/custom.tfvars"])
        args = run.call_args.args[0]
        env = run.call_args.kwargs["env"]
        self.assertEqual(args[0:2], ["tofu", "plan"])
        self.assertTrue(args[2].startswith("-out="))
        self.assertEqual(args[3], "-var-file=/tmp/custom.tfvars")
        self.assertEqual(env["TF_VAR_ha_token"], "secret-token-value")
        self.assertEqual(env["TF_VAR_ha_url"], "http://192.168.2.3:8123")

    def test_failed_plan_removes_previous_saved_plan(self):
        state = self.state_dir()
        state.mkdir(parents=True, exist_ok=True)
        saved_plan = state / "reviewed.tfplan"
        saved_plan.write_text("stale plan")
        with patch.object(
            manage.subprocess,
            "run",
            side_effect=subprocess.CalledProcessError(1, ["tofu", "plan"]),
        ):
            with self.assertRaises(subprocess.CalledProcessError):
                manage.main(["plan"])
        self.assertFalse(saved_plan.exists())

    def test_apply_requires_and_consumes_saved_plan(self):
        with self.assertRaisesRegex(RuntimeError, "Run plan"):
            manage.main(["apply"])

        state = self.state_dir()
        state.mkdir(parents=True, exist_ok=True)
        saved_plan = state / "reviewed.tfplan"
        saved_plan.write_text("reviewed plan")
        with patch.object(manage.subprocess, "run") as run:
            manage.main(["apply"])
        self.assertEqual(run.call_args.args[0], ["tofu", "apply", str(saved_plan)])
        self.assertFalse(saved_plan.exists())

    def test_failed_apply_still_invalidates_saved_plan(self):
        state = self.state_dir()
        state.mkdir(parents=True, exist_ok=True)
        saved_plan = state / "reviewed.tfplan"
        saved_plan.write_text("reviewed plan")
        with patch.object(
            manage.subprocess,
            "run",
            side_effect=subprocess.CalledProcessError(1, ["tofu", "apply"]),
        ):
            with self.assertRaises(subprocess.CalledProcessError):
                manage.main(["apply"])
        self.assertFalse(saved_plan.exists())

    def test_import_constructs_expected_command_and_validates_arity(self):
        with self.assertRaisesRegex(RuntimeError, "Usage: home-assistant-tf import"):
            manage.main(["import", "homeassistant_area.desk"])

        with patch.object(manage.subprocess, "run") as run:
            manage.main(["import", "homeassistant_area.desk", "desk"])
        self.assertEqual(
            run.call_args.args[0],
            ["tofu", "import", "homeassistant_area.desk", "desk"],
        )

    def test_age_secret_decryption_from_secrets_root_never_prints_secret(self):
        del os.environ["HA_TOKEN"]
        del os.environ["TF_VAR_state_passphrase"]
        secrets_root = self.root / "secrets"
        (secrets_root / "homelab").mkdir(parents=True)
        token_age = secrets_root / "homelab/home-assistant-token.age"
        pass_age = secrets_root / "homelab/home-assistant-state-passphrase.age"
        token_age.write_text("ciphertext-token")
        pass_age.write_text("ciphertext-passphrase")
        os.environ["TOFU_SECRETS_ROOT"] = str(secrets_root)

        calls = []

        def fake_run(cmd, **kwargs):
            calls.append((cmd, kwargs))
            if cmd[0] == "age":
                if cmd[-1].endswith("token.age"):
                    return subprocess.CompletedProcess(cmd, 0, b"super-secret-ha-token\n", b"")
                return subprocess.CompletedProcess(
                    cmd, 0, b"super-secret-passphrase-at-least-32-chars\n", b""
                )
            return subprocess.CompletedProcess(cmd, 0)

        stdout = io.StringIO()
        stderr = io.StringIO()
        with (
            patch.object(manage.subprocess, "run", side_effect=fake_run),
            contextlib.redirect_stdout(stdout),
            contextlib.redirect_stderr(stderr),
        ):
            manage.main(["plan"])

        self.assertEqual(stdout.getvalue(), "")
        self.assertEqual(stderr.getvalue(), "")
        tofu_call = next(c for c in calls if c[0][0] == "tofu")
        self.assertEqual(tofu_call[1]["env"]["TF_VAR_ha_token"], "super-secret-ha-token")
        self.assertEqual(
            tofu_call[1]["env"]["TF_VAR_state_passphrase"],
            "super-secret-passphrase-at-least-32-chars",
        )

    def test_failed_age_decryption_withholds_stderr(self):
        del os.environ["HA_TOKEN"]
        token_age = self.root / "token.age"
        token_age.write_text("ciphertext")
        os.environ["HA_TOKEN_FILE"] = str(token_age)

        def fake_run(cmd, **kwargs):
            return subprocess.CompletedProcess(cmd, 1, b"", b"sensitive-stderr-leak")

        with patch.object(manage.subprocess, "run", side_effect=fake_run):
            with self.assertRaises(RuntimeError) as ctx:
                manage.main(["plan"])
        self.assertIn("command output withheld", str(ctx.exception))
        self.assertNotIn("sensitive-stderr-leak", str(ctx.exception))

    def test_file_prefix_loads_plaintext_secret_file(self):
        token_file = self.root / "token.txt"
        token_file.write_text("file-prefix-token\n")
        os.environ["HA_TOKEN"] = f"file:{token_file}"
        with patch.object(manage.subprocess, "run") as run:
            manage.main(["plan"])
        self.assertEqual(run.call_args.kwargs["env"]["TF_VAR_ha_token"], "file-prefix-token")


if __name__ == "__main__":
    unittest.main()
