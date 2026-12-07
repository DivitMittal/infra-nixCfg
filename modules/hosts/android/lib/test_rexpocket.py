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

    def test_accepts_ssh_user(self):
        rexpocket.check_manifest({"hosts": [host(sshUser="div", port=22)], "settings": {}})

    def test_rejects_ssh_secrets(self):
        for field in rexpocket.DEVICE_FIELDS:
            with self.assertRaisesRegex(ValueError, "keystore"):
                rexpocket.check_manifest({"hosts": [host(sshUser="div", **{field: "x"})], "settings": {}})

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

    def test_replaces_declared_and_keeps_manual_hosts(self):
        start = ET.fromstring('<map><string name="hosts">[{"id":"a","host":"x"},{"id":"manual"}]</string></map>')
        changes, root = rexpocket.desired(start, self.manifest)
        self.assertIn("hosts: T3", changes)
        self.assertEqual(len(root.findall("./*[@name='hosts']")), 1)
        hosts = json.loads(root.find("./string[@name='hosts']").text)
        self.assertEqual(hosts, [host(), {"id": "manual"}])


class SshMergeTests(unittest.TestCase):
    sealed = {"sshPassword": "v1:p", "sshPrivateKey": "v1:k", "sshPassphrase": "v1:q", "sshHostKey": "SHA256:f"}

    def test_keeps_device_fields_on_same_endpoint(self):
        declared = host(sshUser="div", port=22, label="New label")
        merged = rexpocket.merge_hosts([{**declared, **self.sealed, "label": "old"}], [declared])
        self.assertEqual(merged, [{**declared, **self.sealed}])
        start = ET.fromstring("<map />")
        start.append(rexpocket.element("hosts", json.dumps(merged)))
        changes, _ = rexpocket.desired(start, {"hosts": [declared], "settings": {}})
        self.assertEqual(changes, [])

    def test_drops_device_fields_when_endpoint_or_id_changes(self):
        declared = host(sshUser="div", port=22)
        for change in ({"host": "10.0.0.1"}, {"port": 2222}, {"sshUser": "root"}, {"id": "b"}):
            old = {**declared, **self.sealed, **change}
            merged = rexpocket.merge_hosts([old], [declared])
            self.assertEqual(merged[0], declared)

    def test_plain_host_never_inherits(self):
        merged = rexpocket.merge_hosts([{**host(), **self.sealed}], [host()])
        self.assertEqual(merged, [host()])

    def test_float_comparison(self):
        start = ET.fromstring('<map><float name="font_scale" value="1.1" /></map>')
        changes, _ = rexpocket.desired(start, {"hosts": [], "settings": {"font_scale": 1.1}})
        self.assertEqual(changes, [])


if __name__ == "__main__":
    unittest.main()
