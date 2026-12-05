import subprocess
import unittest
from unittest.mock import patch

from aera_theme import FILES, changes, deploy, palette

CONFIG = dict(theme="graphite", accent="16C8FF", themed_home_icons=False)
ORIGINAL = b"# native\r\naccent=aaaaaa\r\nother=\xff\r\ntheme=graphite\r\nthemed_home_icons=0"
DESIRED = palette(CONFIG)
UPDATED = ORIGINAL.replace(b"aaaaaa", b"16c8ff")
IDENTITY = b"recovery\nmacan\naera_macan\n"


class ThemeTest(unittest.TestCase):
    def test_preserves_unmanaged_bytes(self):
        self.assertEqual(changes(ORIGINAL, DESIRED),
                         (UPDATED, [("accent", b"aaaaaa", b"16c8ff")]))
        self.assertEqual(changes(UPDATED, DESIRED), (UPDATED, []))

    def test_rejects_invalid_input(self):
        for invalid in (dict(accent="#000000"), dict(theme="a\nb=c"),
                        dict(themed_home_icons=1), dict(extra=True)):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                palette(CONFIG | invalid)
        for original in (ORIGINAL + b"\naccent=aaaaaa", ORIGINAL.replace(b"accent=", b"other=")):
            with self.assertRaises(ValueError):
                changes(original, DESIRED)

    @patch("aera_theme.subprocess.run")
    def test_plan_never_writes(self, run):
        run.side_effect = [reply(IDENTITY), reply(ORIGINAL), reply(UPDATED)]
        self.assertEqual(deploy("serial", DESIRED, False), 3)
        self.assertEqual(run.call_count, 3)
        self.assertTrue(all(call.kwargs["input"] is None for call in run.call_args_list))

    @patch("aera_theme.subprocess.run")
    def test_apply_verifies_changed_file_only(self, run):
        run.side_effect = [reply(IDENTITY), reply(UPDATED), reply(ORIGINAL),
                           reply(b""), reply(UPDATED)]
        self.assertEqual(deploy("serial", DESIRED, True), 0)
        self.assertEqual(run.call_args_list[3].kwargs["input"], UPDATED)
        self.assertIn(FILES[1], run.call_args_list[3].args[0][-1])
        self.assertEqual(run.call_count, 5)

    @patch("aera_theme.subprocess.run")
    def test_missing_second_file_aborts_before_writes(self, run):
        run.side_effect = [reply(IDENTITY), reply(ORIGINAL), subprocess.CalledProcessError(1, "adb")]
        with self.assertRaisesRegex(ValueError, "unlock /data"):
            deploy("serial", DESIRED, True)
        self.assertTrue(all(call.kwargs["input"] is None for call in run.call_args_list))

    @patch("aera_theme.subprocess.run", return_value=subprocess.CompletedProcess([], 0, b"normal\nmacan\n"))
    def test_wrong_target_is_rejected(self, run):
        with self.assertRaisesRegex(ValueError, "booted into AERA"):
            deploy("serial", DESIRED, True)
        run.assert_called_once()


def reply(stdout):
    return subprocess.CompletedProcess([], 0, stdout)
