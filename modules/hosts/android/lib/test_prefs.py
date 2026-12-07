"""Device-free checks for the SharedPreferences helpers."""

import unittest
import xml.etree.ElementTree as ET

import prefs


class MergeTests(unittest.TestCase):
    def test_merge_keeps_other_keys_and_is_idempotent(self):
        root = ET.fromstring('<map><string name="other">x</string><boolean name="a" value="false" /></map>')
        changed, merged = prefs.merge(root, {"a": True, "f": 1.5})
        self.assertEqual(changed, ["a", "f"])
        self.assertEqual(merged.find("./string[@name='other']").text, "x")
        self.assertEqual(prefs.merge(merged, {"a": True, "f": 1.5})[0], [])


if __name__ == "__main__":
    unittest.main()
