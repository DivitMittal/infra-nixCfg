"""Device-free checks for the EnforceDoze reconciler."""

import unittest

import enforcedoze


DUMPSYS = """
Whitelist user apps:
  user,com.tailscale.ipn
  user,com.akylas.enforcedoze
system,1000,com.android.systemui
"""


def manifest():
    return {
        "package": "com.akylas.enforcedoze",
        "allow": ["com.tailscale.ipn", "org.telegram.messenger.web"],
        "settings": {"executionMode": "root", "dozeEnterDelay": 0, "turnOffWiFiInDoze": False},
    }


class AllowlistTests(unittest.TestCase):
    def test_parse_user_packages_only(self):
        self.assertEqual(enforcedoze.parse_allowlist(DUMPSYS),
                         {"com.tailscale.ipn", "com.akylas.enforcedoze"})

    def test_check_manifest_accepts(self):
        enforcedoze.check_manifest(manifest())

    def test_check_manifest_rejects_unknown_setting(self):
        bad = manifest()
        bad["settings"]["turnOffTheSun"] = True
        with self.assertRaisesRegex(ValueError, "unknown"):
            enforcedoze.check_manifest(bad)

    def test_check_manifest_rejects_wrong_type(self):
        bad = manifest()
        bad["settings"]["dozeEnterDelay"] = "0"
        with self.assertRaisesRegex(ValueError, "int"):
            enforcedoze.check_manifest(bad)

    def test_check_manifest_rejects_bad_package(self):
        bad = manifest()
        bad["allow"] = ["not a package"]
        with self.assertRaisesRegex(ValueError, "allowlist"):
            enforcedoze.check_manifest(bad)


if __name__ == "__main__":
    unittest.main()
