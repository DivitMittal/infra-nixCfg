"""Failure boundaries for the Datadog stack runner."""

import importlib.util
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("datadog_manage", Path(__file__).with_name("manage.py"))
manage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(manage)


class DatadogOperations(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        root = Path(self.temporary.name)
        configuration = root / "config.json"
        configuration.write_text("{}\n")
        self.environment = patch.dict(
            os.environ,
            {
                "TF_VAR_state_passphrase": "test-passphrase-is-at-least-32-characters",
                "XDG_STATE_HOME": str(root),
                "DATADOG_TF_CONFIG": str(configuration),
                "DATADOG_TF_LOCK": str(configuration),
                "DD_API_KEY": "",
                "DD_APP_KEY": "",
            },
            clear=True,
        )
        self.environment.start()
        self.addCleanup(self.environment.stop)

    def test_rejects_a_short_passphrase(self):
        os.environ["TF_VAR_state_passphrase"] = "short"
        with patch.object(manage.sys, "argv", ["datadog-personal", "plan"]):
            with self.assertRaises(RuntimeError):
                manage.main()

    def test_plan_requires_both_keys(self):
        os.environ["DD_API_KEY"] = "api"
        with patch.object(manage.sys, "argv", ["datadog-personal", "plan"]):
            with self.assertRaises(RuntimeError):
                manage.main()

    def test_apply_requires_a_reviewed_plan(self):
        os.environ["DD_API_KEY"] = "api"
        os.environ["DD_APP_KEY"] = "app"
        with patch.object(manage.sys, "argv", ["datadog-personal", "apply"]):
            with self.assertRaises(RuntimeError):
                manage.main()

    def test_file_credential_is_not_echoed(self):
        secret = Path(os.environ["XDG_STATE_HOME"]) / "key"
        secret.write_text("super-secret-api-key\n")
        os.environ["DD_API_KEY"] = "file:" + str(secret)
        self.assertEqual(manage.credential("DD_API_KEY"), "super-secret-api-key")
