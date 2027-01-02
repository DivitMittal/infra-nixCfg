import copy
import importlib.util
import json
from pathlib import Path
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
MODULE = importlib.util.spec_from_file_location("updater", ROOT / "utils/update-aqua-manifest.py")
updater = importlib.util.module_from_spec(MODULE)
MODULE.loader.exec_module(updater)


class ManifestTest(unittest.TestCase):
    def setUp(self):
        self.spec = json.loads((ROOT / "tests/fixtures/aqua-jq-spec.json").read_text(encoding="utf-8"))
        self.spec["platforms"] = {"x86_64-linux": self.spec["platforms"]["x86_64-linux"]}
        self.row = {
            "id": "github_release/github.com/jqlang/jq/jq-1.8.1/jq-linux-amd64",
            "algorithm": "sha256",
            "checksum": "AB" * 32,
        }
        self.lock = {"checksums": [self.row]}

    def test_update_uses_pinned_registry_and_release(self):
        def run(command, *, cwd, check):
            self.assertEqual(command, ["aqua", "--config", str(Path(cwd) / "aqua.yaml"), "update-checksum"])
            self.assertTrue(check)
            config = json.loads(Path(command[2]).read_text(encoding="utf-8"))
            self.assertEqual(config["registries"], [{"type": "standard", "ref": "v4.155.1"}])
            self.assertEqual(config["packages"], [{"name": "jqlang/jq@jq-1.8.1"}])
            (Path(cwd) / "aqua-checksums.json").write_text(json.dumps(self.lock), encoding="utf-8")

        with patch.object(updater.subprocess, "run", side_effect=run):
            manifest = updater.update(self.spec, "aqua")

        self.assertEqual(manifest["version"], "1.8.1")
        self.assertEqual(manifest["platforms"]["x86_64-linux"], {
            "format": "raw",
            "hash": "sha256-q6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6s=",
            "url": "https://github.com/jqlang/jq/releases/download/jq-1.8.1/jq-linux-amd64",
        })

    def test_rejects_missing_duplicate_and_stale_checksums(self):
        stale = dict(self.row, id=self.row["id"].replace("jq-1.8.1", "jq-1.7.1"))
        for entries in ([], [self.row, self.row], [stale]):
            with self.subTest(entries=entries), self.assertRaisesRegex(ValueError, "exactly one Aqua checksum"):
                updater.materialize(self.spec, {"checksums": entries})

    def test_rejects_invalid_digest(self):
        for row in (dict(self.row, checksum="1"), dict(self.row, algorithm="sha512")):
            with self.subTest(row=row), self.assertRaisesRegex(ValueError, "valid SHA-256"):
                updater.materialize(self.spec, {"checksums": [row]})

    def test_archive_executable_path(self):
        entry = self.spec["platforms"]["x86_64-linux"]
        entry.update(format="tar.gz", executable="release/bin/jq")
        result = updater.materialize(self.spec, self.lock)
        self.assertEqual(result["platforms"]["x86_64-linux"]["executable"], "release/bin/jq")
        entry["executable"] = "release/../jq"
        with self.assertRaisesRegex(ValueError, "relative archive path"):
            updater.materialize(self.spec, self.lock)


    def test_rejects_malformed_spec_and_lockfile_shapes(self):
        cases = []

        spec = copy.deepcopy(self.spec)
        spec["platforms"] = [spec["platforms"]["x86_64-linux"]]
        cases.append((spec, self.lock, "platforms must be a JSON object"))

        spec = copy.deepcopy(self.spec)
        spec["platforms"]["x86_64-linux"] = None
        cases.append((spec, self.lock, "platform must be a JSON object"))

        spec = copy.deepcopy(self.spec)
        spec["platforms"]["x86_64-linux"]["asset"] = 123
        cases.append((spec, self.lock, "asset must be a nonempty string"))

        cases.append((self.spec, [self.row], "lockfile must be a JSON object"))
        cases.append((self.spec, {"checksums": {"x": self.row}}, "checksums must be a list"))
        cases.append((self.spec, {"checksums": ["row"]}, "checksums must be a list"))

        row = dict(self.row, checksum=123)
        cases.append((self.spec, {"checksums": [row]}, "valid SHA-256"))

        for spec, lock, message in cases:
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                updater.materialize(spec, lock)

    def test_update_rejects_non_string_fields(self):
        for field, value in (("package", 123), ("pname", None), ("tag", ["jq-1.8.1"])):
            spec = copy.deepcopy(self.spec)
            spec[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                updater.update(spec, "aqua")


if __name__ == "__main__":
    unittest.main()
