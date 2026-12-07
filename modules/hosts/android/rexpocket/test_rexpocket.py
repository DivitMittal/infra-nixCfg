"""Device-free checks for the RexPocket preferences reconciler."""

import json
import unittest
import xml.etree.ElementTree as ET

import rexpocket


def host(**overrides):
    base = {"id": "a", "label": "T3", "host": "192.168.2.8", "port": 7297, "plaintext": True,
            "viaTailscale": False, "sshUser": "", "sshPassword": "", "sshPrivateKey": "",
            "sshPassphrase": "", "sshHostKey": ""}
    return {**base, **overrides}


class ManifestTests(unittest.TestCase):
    def test_accepts_plain_host(self):
        rexpocket.check_manifest({"hosts": [host()], "settings": {"design_mode": "Dark"}})

    def test_rejects_ssh(self):
        with self.assertRaisesRegex(ValueError, "keystore"):
            rexpocket.check_manifest({"hosts": [host(sshUser="div")], "settings": {}})

    def test_rejects_unknown_field(self):
        bad = host()
        bad["extra"] = 1
        with self.assertRaisesRegex(ValueError, "fields"):
            rexpocket.check_manifest({"hosts": [bad], "settings": {}})

    def test_rejects_hosts_in_settings(self):
        with self.assertRaises(ValueError):
            rexpocket.check_manifest({"hosts": [], "settings": {"hosts": "[]"}})


class DesiredTests(unittest.TestCase):
    manifest = {"hosts": [host()], "settings": {"background_alerts": True, "font_scale": 1.1}}

    def test_fresh_file(self):
        changes, root = rexpocket.desired(ET.Element("map"), self.manifest)
        self.assertEqual(len(changes), 3)
        self.assertEqual(json.loads(root.find("./string[@name='hosts']").text), [host()])
        self.assertEqual(root.find("./boolean[@name='background_alerts']").get("value"), "true")

    def test_idempotent_and_keeps_app_state(self):
        start = ET.fromstring('<map><string name="last:a">s1</string></map>')
        _, root = rexpocket.desired(start, self.manifest)
        changes, again = rexpocket.desired(root, self.manifest)
        self.assertEqual(changes, [])
        self.assertEqual(again.find("./string[@name='last:a']").text, "s1")

    def test_replaces_hosts(self):
        start = ET.fromstring('<map><string name="hosts">[{"id":"old"}]</string></map>')
        changes, root = rexpocket.desired(start, self.manifest)
        self.assertIn("hosts: T3", changes)
        self.assertEqual(len(root.findall("./*[@name='hosts']")), 1)

    def test_float_comparison(self):
        start = ET.fromstring('<map><float name="font_scale" value="1.1" /></map>')
        changes, _ = rexpocket.desired(start, {"hosts": [], "settings": {"font_scale": 1.1}})
        self.assertEqual(changes, [])


if __name__ == "__main__":
    unittest.main()
