"""Device-free checks for the UniClipboard reconciler."""

import unittest

import uniclipboard


def manifest():
    return {
        "package": "app.uniclipboard.android",
        "settings": {"device_name": "M1", "auto_apply_received": True},
        "telemetry": False,
    }


class ManifestTests(unittest.TestCase):
    def test_accepts(self):
        uniclipboard.check_manifest(manifest())

    def test_null_telemetry_is_unmanaged(self):
        ok = manifest()
        ok["telemetry"] = None
        uniclipboard.check_manifest(ok)

    def test_rejects_unknown_setting(self):
        bad = manifest()
        bad["settings"]["cloud"] = True
        with self.assertRaisesRegex(ValueError, "unknown"):
            uniclipboard.check_manifest(bad)

    def test_rejects_wrong_type(self):
        bad = manifest()
        bad["settings"]["enabled"] = "yes"
        with self.assertRaisesRegex(ValueError, "bool"):
            uniclipboard.check_manifest(bad)

    def test_rejects_bad_telemetry(self):
        bad = manifest()
        bad["telemetry"] = "off"
        with self.assertRaisesRegex(ValueError, "telemetry"):
            uniclipboard.check_manifest(bad)


if __name__ == "__main__":
    unittest.main()
