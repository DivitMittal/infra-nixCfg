"""Verify the M1 CLI cannot reconcile B1 or an unauthorized device."""

from pathlib import Path
import string
import unittest
from unittest.mock import Mock, patch
import xml.etree.ElementTree as ET

import keyboard


LAYOUT = (Path(__file__).parent / "layout.xml").read_text()
DIRECTIONS = ("c", "n", "ne", "e", "se", "s", "sw", "w", "nw")


class LayoutTests(unittest.TestCase):
    def setUp(self):
        self.rows = ET.fromstring(LAYOUT).findall("row")
        self.keys = [key for row in self.rows for key in row]

    def test_rows_fill_the_width(self):
        for row in self.rows:
            self.assertAlmostEqual(sum(float(k.get("width", 1)) + float(k.get("shift", 0)) for k in row), 10, places=2)

    def test_every_ascii_character_is_reachable(self):
        values = {k.get(d) for k in self.keys for d in DIRECTIONS} - {None}
        values |= {m.get("b") for m in ET.fromstring(LAYOUT).iter("shift") if m.get("a") in values}
        values = {v[1:] if len(v) == 2 and v[0] == "\\" else v for v in values}
        missing = {chr(c) for c in range(33, 127)} - values - set(string.ascii_uppercase)
        self.assertEqual(missing, set())

    def test_numbers_and_symbols_keep_tltr_positions(self):
        swipes = {k.get("c"): k.get("ne") for k in self.keys}
        expected = dict(zip("uiojklnm,.", "7894560123")) | dict(zip("qwerasdfcvyhp;", "!@#$&[{(<>%*+-"))
        self.assertEqual({k: swipes[k].lstrip("\\") for k in expected}, expected)

    def test_editing_swipes_follow_ctrl_shortcuts(self):
        keys = {k.get("c"): k for k in self.keys}
        self.assertEqual(keys["a"].get("se"), "selectAll")
        for letter, action in {"z": "undo", "y": "redo", "x": "cut", "c": "copy", "v": "paste"}.items():
            self.assertEqual(keys[letter].get("sw"), action)

    def test_letters_are_single_taps(self):
        taps = [k.get("c") for k in self.keys]
        for letter in string.ascii_lowercase:
            self.assertEqual(taps.count(letter), 1, letter)


class PrefsTests(unittest.TestCase):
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
