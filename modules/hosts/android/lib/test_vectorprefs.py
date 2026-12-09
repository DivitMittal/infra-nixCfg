"""Device-free checks for the vector-module prefs reconciler."""

import unittest

import vectorprefs


def manifest(module):
    store = vectorprefs.STORES[module]
    key = next(iter(store["settings"]))
    return {"package": store["package"], "file": store["file"], "settings": {key: True}}


class ManifestTests(unittest.TestCase):
    def test_known_modules_accept(self):
        for module in ("waenhancer", "instaeclipse"):
            vectorprefs.check_manifest(manifest(module))

    def test_rejects_unknown_setting(self):
        bad = manifest("waenhancer")
        bad["settings"]["not_a_switch"] = True
        with self.assertRaisesRegex(ValueError, "unknown"):
            vectorprefs.check_manifest(bad)

    def test_rejects_wrong_type(self):
        bad = manifest("instaeclipse")
        bad["settings"]["isGhostSeen"] = "yes"
        with self.assertRaisesRegex(ValueError, "bool"):
            vectorprefs.check_manifest(bad)

    def test_rejects_wrong_file(self):
        bad = manifest("instaeclipse")
        bad["file"] = "instaeclipse_settings.json"
        with self.assertRaisesRegex(ValueError, "prefs file"):
            vectorprefs.check_manifest(bad)

    def test_rejects_unknown_package(self):
        bad = manifest("waenhancer")
        bad["package"] = "com.example.other"
        with self.assertRaisesRegex(ValueError, "unknown module"):
            vectorprefs.check_manifest(bad)

    def test_path_uses_the_declared_file(self):
        item = manifest("instaeclipse")
        self.assertEqual(
            vectorprefs.prefs_path(item),
            "/data/data/ps.reso.instaeclipse/shared_prefs/instaeclipse_prefs.xml",
        )

    def test_telgami_uses_the_remote_store(self):
        item = manifest("telgami")
        vectorprefs.check_manifest(item)
        self.assertEqual(vectorprefs.vector_group(item), "features")

    def test_boolean_round_trip(self):
        self.assertTrue(vectorprefs.read_boolean(vectorprefs.java_boolean(True)))
        self.assertFalse(vectorprefs.read_boolean(vectorprefs.java_boolean(False)))
        self.assertIsNone(vectorprefs.read_boolean(b"not java"))


if __name__ == "__main__":
    unittest.main()
