"""Device-free checks for the Syncthing-Fork config reconciler."""

import unittest
import xml.etree.ElementTree as ET

import syncthing

LOCAL = "AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA-AAAAAAA"
L1 = "PR66FUD-TEJB5XS-D7VZRPU-U6FVSZP-6NMHTSC-HZGA7E6-DQRD7LY-7SKJPQ4"
GENERATED = f"""<configuration version="51">
  <device id="{LOCAL}" name="localhost"><address>dynamic</address></device>
  <gui enabled="true" tls="true"><address>127.0.0.1:8384</address></gui>
  <options />
</configuration>"""


def manifest():
    return {
        "package": "com.github.catfriend1.syncthingfork",
        "name": "M1",
        "devices": {"L1": {"id": L1, "addresses": ["dynamic"]}},
        "folders": {"default": {"label": "Sync", "path": "/storage/emulated/0/Sync",
                                "type": "sendreceive", "devices": ["L1"]}},
        "settings": {"always_run_in_background": True},
    }


class ConfigTests(unittest.TestCase):
    def test_fresh_config(self):
        root = ET.fromstring(GENERATED)
        changes = syncthing.apply_config(root, LOCAL, manifest())
        self.assertIn("add device L1", changes)
        self.assertIn("add folder default", changes)
        self.assertEqual([c.tag for c in root], ["folder", "device", "device", "gui", "options"])
        shared = {d.get("id") for d in root.find("./folder").findall("device")}
        self.assertEqual(shared, {LOCAL, L1})

    def test_idempotent(self):
        root = ET.fromstring(GENERATED)
        syncthing.apply_config(root, LOCAL, manifest())
        again = ET.fromstring(ET.tostring(root))
        self.assertEqual(syncthing.apply_config(again, LOCAL, manifest()), [])

    def test_keeps_phone_added_entries(self):
        root = ET.fromstring(GENERATED.replace("<gui", '<folder id="extra" path="/x" /><gui'))
        syncthing.apply_config(root, LOCAL, manifest())
        self.assertIsNotNone(root.find("./folder[@id='extra']"))

    def test_check_manifest_rejects_unknown_peer(self):
        bad = manifest()
        bad["folders"]["default"]["devices"] = ["T3"]
        with self.assertRaisesRegex(ValueError, "undeclared"):
            syncthing.check_manifest(bad)

    def test_check_manifest_accepts(self):
        syncthing.check_manifest(manifest())


if __name__ == "__main__":
    unittest.main()
