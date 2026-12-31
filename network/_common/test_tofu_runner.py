"""Unit tests for the shared OpenTofu + age runner."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


sys.path.insert(0, str(Path(__file__).resolve().parent))
import tofu_runner  # noqa: E402


class TofuRunnerTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.home = self.root / "home"
        self.home.mkdir()
        self.env = patch.dict(
            os.environ,
            {
                "HOME": str(self.home),
                "XDG_STATE_HOME": str(self.root / "state"),
            },
            clear=True,
        )
        self.env.start()
        self.addCleanup(self.env.stop)

    def test_default_age_identity_prefers_id_mlkem(self):
        agenix_dir = self.home / ".ssh/agenix"
        agenix_dir.mkdir(parents=True)
        ed = agenix_dir / "id_ed25519"
        ed.write_text("ed")
        self.assertEqual(tofu_runner.default_age_identity(), ed)

        mlkem = agenix_dir / "id_mlkem"
        mlkem.write_text("mlkem")
        self.assertEqual(tofu_runner.default_age_identity(), mlkem)

    def test_decrypt_uses_age_and_withholds_stderr(self):
        agenix_dir = self.home / ".ssh/agenix"
        agenix_dir.mkdir(parents=True)
        mlkem = agenix_dir / "id_mlkem"
        mlkem.write_text("key")
        secret = self.root / "secret.age"
        secret.write_text("ciphertext")

        with patch.object(
            tofu_runner.subprocess,
            "run",
            return_value=subprocess.CompletedProcess([], 0, b"decrypted\n", b""),
        ) as run:
            self.assertEqual(tofu_runner.decrypt_age_file(secret), "decrypted")
        self.assertEqual(run.call_args.args[0], ["age", "--decrypt", "-i", str(mlkem), str(secret)])

        with patch.object(
            tofu_runner.subprocess,
            "run",
            return_value=subprocess.CompletedProcess([], 1, b"", b"leak"),
        ):
            with self.assertRaises(RuntimeError) as ctx:
                tofu_runner.decrypt_age_file(secret)
        self.assertIn("command output withheld", str(ctx.exception))
        self.assertNotIn("leak", str(ctx.exception))

    def test_state_directory_uses_unified_tofu_root(self):
        self.assertEqual(
            tofu_runner.state_directory("switch-S1"),
            self.root / "state/infra-nixCfg/tofu/switch-S1",
        )

    def test_migrate_legacy_state_dir_moves_once_and_never_overwrites(self):
        target = tofu_runner.state_directory("home-assistant")
        legacy = self.root / "state/infra-nixCfg/home-assistant"
        # Neither exists: no-op
        self.assertFalse(tofu_runner.migrate_legacy_state_dir(target, "infra-nixCfg/home-assistant"))
        self.assertFalse(target.exists())

        # Legacy exists only: moves and tightens mode to 0700
        legacy.mkdir(parents=True, mode=0o755)
        (legacy / "state.tfstate").write_text("legacy-state")
        self.assertTrue(tofu_runner.migrate_legacy_state_dir(target, "infra-nixCfg/home-assistant"))
        self.assertFalse(legacy.exists())
        self.assertEqual((target / "state.tfstate").read_text(), "legacy-state")
        self.assertEqual(target.stat().st_mode & 0o777, 0o700)

        # Target already exists: never overwrites
        legacy.mkdir(parents=True)
        (legacy / "state.tfstate").write_text("stale-legacy")
        self.assertFalse(tofu_runner.migrate_legacy_state_dir(target, "infra-nixCfg/home-assistant"))
        self.assertEqual((target / "state.tfstate").read_text(), "legacy-state")


if __name__ == "__main__":
    unittest.main()
