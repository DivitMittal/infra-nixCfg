"""Failure boundaries for the Sentry stack runner."""

import importlib.util
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("sentry_manage", Path(__file__).with_name("manage.py"))
manage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(manage)


class SentryOperations(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        root = Path(self.temporary.name)
        configuration = root / "config.json"
        configuration.write_text("{}\n")
        self.root = root
        self.environment = patch.dict(
            os.environ,
            {
                "TF_VAR_state_passphrase": "test-passphrase-is-at-least-32-characters",
                "TF_VAR_sentry_organization": "example",
                "TF_VAR_sentry_team": "homelab",
                "XDG_STATE_HOME": str(root),
                "SENTRY_TF_CONFIG": str(configuration),
                "SENTRY_TF_LOCK": str(configuration),
                "SENTRY_AUTH_TOKEN": "",
            },
            clear=True,
        )
        self.environment.start()
        self.addCleanup(self.environment.stop)

    def test_requires_the_organization_slug(self):
        os.environ["TF_VAR_sentry_organization"] = ""
        with patch.object(manage.sys, "argv", ["sentry-personal", "plan"]):
            with self.assertRaises(RuntimeError):
                manage.main()
