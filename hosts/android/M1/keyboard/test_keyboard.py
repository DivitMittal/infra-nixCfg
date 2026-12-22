"""Verify the M1 CLI cannot reconcile B1 or an unauthorized device."""

import unittest
from unittest.mock import Mock, patch
import xml.etree.ElementTree as ET

import keyboard


LAYOUT = """<keyboard name="T"><row><key c="a"/><key c="b" split_before="true"/></row>
<row><key width="2" c="space" split_at="1" w="cursor_left" e="cursor_right"/></row></keyboard>"""


class SplitTests(unittest.TestCase):
    def test_parts_rows_and_wide_keys(self):
        rows = ET.fromstring(keyboard.split_layout(LAYOUT, 1.4)).findall("row")
        self.assertEqual([k.get("shift") for k in rows[0]], [None, "1.4"])
        left, right = rows[1]
        self.assertEqual((left.get("c"), left.get("width"), left.get("w"), left.get("e")),
                         ("space", "1", "cursor_left", None))
        self.assertEqual((right.get("c"), right.get("width"), right.get("shift"), right.get("e")),
                         ("space", "1", "1.4", "cursor_right"))

    def test_rejects_row_without_marker(self):
        with self.assertRaisesRegex(ValueError, "split marker"):
            keyboard.split_layout("<keyboard><row><key c='a'/></row></keyboard>")

    def test_landscape_keeps_plain_layout(self):
        self.assertEqual(keyboard.desired_layouts(LAYOUT)[1]["xml"], LAYOUT)

    def written_prefs(self):
        root = ET.fromstring('<map><string name="theme">system</string><int name="other" value="3"/></map>')
        with patch.object(keyboard, "_write_prefs"):
            keyboard.write_prefs(None, "p", root, LAYOUT, "1")
        return root

    def test_write_sets_managed_prefs_only(self):
        root = self.written_prefs()
        self.assertEqual(len(root.findall("./*[@name='theme']")), 1)
        self.assertEqual({e.get("name"): keyboard.pref_value(root, e.get("name")) for e in root},
                         {"other": 3, **keyboard.PREFS})

    def test_any_drift_is_pending(self):
        with patch.object(keyboard, "_read_prefs", return_value=(self.written_prefs(), ["layouts"])):
            self.assertEqual(keyboard.read_prefs(None, "p")[1], ["layouts"])
        for name in keyboard.PREFS:
            root = self.written_prefs()
            root.remove(root.find(f"./*[@name='{name}']"))
            with patch.object(keyboard, "_read_prefs", return_value=(root, ["layouts"])):
                self.assertIsNone(keyboard.read_prefs(None, "p")[1], name)


class IdentityTests(unittest.TestCase):
    def test_accepts_m1(self):
        device = Mock()
        device.adb.return_value = "device"
        device.shell.side_effect = ["CPH2767", "OP612DL1"]
        keyboard.verify(device)

    def test_rejects_b1(self):
        device = Mock()
        device.adb.return_value = "device"
        device.shell.return_value = "C69_M_STAR"
        with self.assertRaisesRegex(RuntimeError, "identity mismatch"):
            keyboard.verify(device)

    def test_rejects_unauthorized_device(self):
        device = Mock()
        device.adb.return_value = "unauthorized"
        with self.assertRaisesRegex(RuntimeError, "authorize"):
            keyboard.verify(device)
        device.shell.assert_not_called()
