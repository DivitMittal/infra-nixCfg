import hashlib
from pathlib import Path
import tempfile
import unittest

import stage

IDENTITY = {"ro.product.model": "CPH2767"}


class FakeDevice:
    def __init__(self, files=None, tasker=True):
        self.files = dict(files or {})
        self.tasker = tasker
        self.pushed = []

    def adb(self, *args):
        if args == ("get-state",):
            return "device"
        assert args[0] == "push"
        self.pushed.append(args[2])
        self.files[args[2]] = Path(args[1]).read_bytes()
        return ""

    def shell(self, *args):
        if args[0] == "getprop":
            return "CPH2767"
        if args[:2] == ("am", "get-current-user"):
            return "0"
        if args[:2] == ("pm", "list"):
            return f"package:{stage.TASKER}" if self.tasker else ""
        if args[0] == "sh":
            data = self.files.get(args[-1])
            return "absent" if data is None else hashlib.sha256(data).hexdigest() + "  " + args[-1]
        if args[0] == "mktemp":
            return stage.DIRECTORY + "/.stage.test"
        if args[0] == "mv":
            self.files[args[3]] = self.files.pop(args[2])
        if args[:2] == ("rm", "-f"):
            self.files.pop(args[2], None)
        return ""


class StageTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.hosts = Path(self.dir.name, "hosts.txt")
        self.hosts.write_text("T2\nT3\n")
        self.files = {"hosts.txt": self.hosts}

    def tearDown(self):
        self.dir.cleanup()

    def test_plan_reports_drift_without_writing(self):
        device = FakeDevice()
        self.assertEqual(stage.reconcile(device, IDENTITY, self.files), 3)
        self.assertEqual(device.pushed, [])

    def test_apply_verifies_then_is_idempotent(self):
        device = FakeDevice()
        self.assertEqual(stage.reconcile(device, IDENTITY, self.files, True), 0)
        self.assertEqual(device.files[stage.DIRECTORY + "/hosts.txt"], b"T2\nT3\n")
        device.pushed.clear()
        self.assertEqual(stage.reconcile(device, IDENTITY, self.files), 0)
        self.assertEqual(device.pushed, [])

    def test_declared_hosts_match_declared_ids_only(self):
        ids = Path(__file__).with_name("hosts.json").read_text()
        self.assertEqual(ids.strip(), '["T2", "T3"]')


if __name__ == "__main__":
    unittest.main()
