import subprocess
import unittest

from twrp import changes, deploy, desired, parse, render

WANTED = desired({"tw_auto_reflashtwrp": "0", "tw_app_prompt": "0"})


def blob(*pairs, trailing=b""):
    return render(list(pairs), trailing)


ORIGINAL = blob(("tw_app_prompt", "1"), ("tw_brightness", "\u00e9x"), ("tw_vendor_only", "7"))


class Runner:
    def __init__(self, identity, files, fail_write=False):
        self.identity, self.files, self.calls = identity, dict(files), []

    def __call__(self, serial, command, data=None):
        self.calls.append((command, data))
        if command.startswith("getprop"):
            return self.identity
        if data is not None:
            path = command.split("p='", 1)[1].split("'", 1)[0]
            self.files[path] = data
            return b""
        path = command.rsplit("cat '", 1)[1].rstrip("'")
        if path not in self.files:
            raise subprocess.CalledProcessError(1, command)
        return self.files[path]


class TwrpTest(unittest.TestCase):
    def test_round_trip_preserves_unknown_records(self):
        records, trailing = parse(ORIGINAL)
        self.assertEqual(render(records, trailing), ORIGINAL)
        updated, drift = changes(records, WANTED)
        self.assertEqual(updated[1:3], records[1:3])
        self.assertEqual(drift, [("tw_app_prompt", "1", "0"), ("tw_auto_reflashtwrp", None, "0")])
        self.assertEqual(changes(updated, WANTED)[1], [])

    def test_rejects_bad_input(self):
        for bad in ({}, {"1x": "0"}, {"k": 0}, {"k": "a\nb"}):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                desired(bad)
        for raw in (b"\x00", b"\x11\x00\x01\x00" + b"\x05\x00ab", ORIGINAL[:-3]):
            with self.assertRaises(ValueError):
                parse(raw)
        with self.assertRaises(ValueError):
            changes(parse(blob(("tw_app_prompt", "1"), ("tw_app_prompt", "1")))[0], WANTED)

    def test_plan_never_writes(self):
        run = Runner(b"cronos\nrecovery\n", {"/data/media/0/TWRP/.twrps": ORIGINAL})
        self.assertEqual(deploy("s", WANTED, False, run), 3)
        self.assertTrue(all(data is None for _, data in run.calls))

    def test_apply_writes_and_verifies(self):
        run = Runner(b"cronos\nunknown\n1\n", {"/sdcard/TWRP/.twrps": ORIGINAL})
        self.assertEqual(deploy("s", WANTED, True, run), 0)
        records = dict(parse(run.files["/sdcard/TWRP/.twrps"])[0])
        self.assertEqual(records["tw_app_prompt"], "0")
        self.assertEqual(records["tw_vendor_only"], "7")
        self.assertEqual(deploy("s", WANTED, False, run), 0)

    def test_rejects_android_and_other_devices(self):
        for identity in (b"cronos\nnormal\n\n", b"macan\nrecovery\n1\n"):
            run = Runner(identity, {"/sdcard/TWRP/.twrps": ORIGINAL})
            with self.subTest(identity=identity), self.assertRaisesRegex(ValueError, "cronos"):
                deploy("s", WANTED, True, run)
            self.assertEqual(len(run.calls), 1)


if __name__ == "__main__":
    unittest.main()
