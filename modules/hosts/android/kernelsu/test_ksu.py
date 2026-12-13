"""Device-free checks for the KernelSU module planner."""

import base64
import hashlib
import io
import json
from contextlib import redirect_stdout
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import ksu


class FakeDevice:
    def __init__(self, listed):
        self.commands = []
        self.digest = ""

    def adb(self, *args):
        self.commands.append(("adb", *args))
        return "device"

    def shell(self, *args):
        self.commands.append(args)
        if args[0] == "su":
            return "0" if args[1:] == ("-c", "id -u") else ""
        if args[:2] == ("mktemp", "-d"):
            return "/data/local/tmp/m1-ksu.test"
        if args[0] == "sha256sum":
            return self.digest
        if args[0] == "getprop":
            return {"ro.product.model": "CPH2767", "ro.product.device": "OP612DL1"}[args[1]]
        return ""


def manifest(directory, enabled=True):
    archive = Path(directory) / "module.zip"
    with ZipFile(archive, "w") as zipped:
        zipped.writestr("module.prop", "id=example-module\n")
    path = Path(directory) / "manifest.json"
    path.write_text(json.dumps({"example-module": {"archive": str(archive), "enable": enabled}}), encoding="utf-8")
    return path


class KsuTests(unittest.TestCase):
    def test_shellscaled_plan_does_not_mutate_preferences(self):
        desired = {"hostname": "m1", "magicDNS": True, "acceptRoutes": False}
        with patch("ksu.modules", return_value={"shellscaled": {"enabled": True}}), \
             patch("ksu.deploy.root_shell", side_effect=["ready", '{"Hostname":"android","RouteAll":false,"CorpDNS":false}', "absent"]) as shell, \
             redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile_tailscale(FakeDevice([]), desired, False), 3)
        self.assertEqual(shell.call_count, 3)

    def test_shellscaled_applies_only_drift_and_verifies(self):
        desired = {"hostname": "m1", "magicDNS": True, "acceptRoutes": False}
        prior = '{"Hostname":"android","RouteAll":false,"CorpDNS":true}'
        after = '{"Hostname":"m1","RouteAll":false,"CorpDNS":false}'
        device = FakeDevice([])
        with patch("ksu.modules", return_value={"shellscaled": {"enabled": True}}), \
             patch("ksu.deploy.root_shell", side_effect=["ready", prior, "absent", "", '{"ok":true}', after, '{"enabled":true}']) as shell, \
             redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile_tailscale(device, desired, True), 0)
        shell.assert_any_call(device, ksu.TAILSCALE, "set", "--hostname=m1", "--accept-dns=false")
        rpc = shell.call_args_list[4].args
        self.assertEqual(json.loads(base64.b64decode(rpc[-1])), {"action": "magicdns", "magicDNSEnabled": True})

    def test_shellscaled_staged_module_does_not_touch_daemon(self):
        with patch("ksu.modules", return_value={"shellscaled": {"update": True}}), \
             patch("ksu.deploy.root_shell") as shell, redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile_tailscale(FakeDevice([]), {}, False), 3)
        shell.assert_not_called()

    def test_plan_reports_missing_module_without_installing(self):
        device = FakeDevice([])
        declared = [("example-module", Path("archive.zip"), "abc", True)]
        output = io.StringIO()
        with redirect_stdout(output):
            self.assertEqual(ksu.reconcile(device, declared, False), 3)
        self.assertIn("install pinned archive", output.getvalue())
        self.assertFalse(any("ksud module install" in " ".join(command) for command in device.commands))

    def test_apply_uses_ksud_and_records_receipt(self):
        device = FakeDevice([])
        with tempfile.TemporaryDirectory() as directory:
            archive = Path(directory) / "module.zip"
            archive.write_bytes(b"pinned")
            digest = hashlib.sha256(archive.read_bytes()).hexdigest()
            device.digest = digest
            with redirect_stdout(io.StringIO()):
                with patch("ksu.modules", side_effect=({}, {"example-module": {"id": "example-module", "enabled": True}})), \
                     patch("ksu.receipt", side_effect=(None, None, digest)), \
                     patch("ksu.locate", return_value="/data/adb/modules_update/example-module"):
                    self.assertEqual(ksu.reconcile(device, [("example-module", archive, digest, True)], True), 0)
        self.assertTrue(any("ksud module install" in " ".join(command) for command in device.commands))
        self.assertTrue(any("ksud module enable" in " ".join(command) for command in device.commands))

    def test_parses_string_booleans_from_resukisu(self):
        raw = json.dumps([{"id": "example-module", "enabled": "true", "remove": "false", "update": "false"}])
        device = FakeDevice([])
        with patch("ksu.ksu", return_value=raw):
            self.assertEqual(ksu.modules(device)["example-module"]["enabled"], "true")
        declared = [("example-module", Path("archive.zip"), "abc", True)]
        with patch("ksu.modules", return_value={"example-module": json.loads(raw)[0]}), patch("ksu.receipt", return_value="abc"):
            self.assertEqual(ksu.reconcile(device, declared, False), 0)

    def test_absent_module_is_uninstalled(self):
        device = FakeDevice([])
        present = {"gone": {"id": "gone", "remove": "false"}}
        with patch("ksu.modules", return_value=present), redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile(device, [("gone", None, None, None)], False), 3)
        with patch("ksu.modules", side_effect=(present, {"gone": {"remove": "true"}})), \
             patch("ksu.ksu") as call, redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile(device, [("gone", None, None, None)], True), 0)
        call.assert_called_once_with(device, "module", "uninstall", "gone")

    def test_broken_rvmm_module_is_reflashed(self):
        device = FakeDevice([])
        broken = {"m": {"id": "m", "enabled": "true", "description": "\u26a0\ufe0f Needs reflash: 'App not installed'"}}
        output = io.StringIO()
        with patch("ksu.modules", return_value=broken), patch("ksu.receipt", return_value="abc"), redirect_stdout(output):
            self.assertEqual(ksu.reconcile(device, [("m", Path("m.zip"), "abc", True)], False), 3)
        self.assertIn("m: reflash pinned archive", output.getvalue())

    def test_root_grants_follow_declaration(self):
        device = FakeDevice([])
        current = {
            "a.keep": {"key": "a.keep", "allow_su": True},
            "b.drop": {"key": "b.drop", "allow_su": True},
            "c.add": {"key": "c.add", "allow_su": False},
        }
        output = io.StringIO()
        with patch("ksu.profiles", return_value=current), redirect_stdout(output):
            self.assertEqual(ksu.reconcile_root(device, {"a.keep", "c.add"}, False), 3)
        self.assertIn("b.drop: revoke root", output.getvalue())
        self.assertIn("c.add: grant root", output.getvalue())
        self.assertNotIn("a.keep", output.getvalue())
        with self.assertRaises(ValueError):
            with tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "root.json"
                path.write_text('["com.android.shell"]')
                ksu.read_root(path)

    def test_merge_config_keeps_unknown_keys_and_exact_scope(self):
        current = {"configVersion": 95, "detailLog": True, "targets": ["b", "a"],
                   "scope": {"old.app": {}, "x.y": {"useWhitelist": True, "excludeSystemApps": True}}}
        declared = {"targets": ["a", "b"], "scope": {"x.y": {"useWhitelist": False}}}
        merged, drift = ksu.merge_config(current, declared, ("scope",))
        self.assertEqual(merged["configVersion"], 95)
        self.assertEqual(merged["scope"], {"x.y": {"useWhitelist": False, "excludeSystemApps": True}})
        self.assertEqual(drift, ["scope.old.app: remove", "scope.x.y: useWhitelist"])
        self.assertEqual(ksu.merge_config(merged, declared, ("scope",))[1], [])

    def test_duck_and_hma_validation(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "c.json"
            path.write_text('{"paused": "no"}')
            with self.assertRaises(ValueError):
                ksu.read_duck(path)
            path.write_text('{"scope": {"bad; rm": {}}}')
            with self.assertRaises(ValueError):
                ksu.read_hma(path)

    def test_vector_scope_drift(self):
        device = FakeDevice([])
        replies = {
            ("modules", "ls"): [{"PACKAGE": "m.a", "STATUS": "enabled"}, {"PACKAGE": "m.b", "STATUS": "enabled"}],
            ("scope", "ls", "m.a"): [{"APP_PACKAGE": "t.a", "USER_ID": 0}],
            ("scope", "ls", "m.b"): [],
        }
        output = io.StringIO()
        with patch("ksu.vector", side_effect=lambda _d, *a: replies[a]), redirect_stdout(output):
            self.assertEqual(ksu.reconcile_vector(device, {"m.a": ["t.a"]}, False), 3)
            self.assertIn("vector m.b: disable", output.getvalue())
            self.assertEqual(ksu.reconcile_vector(device, {"m.a": ["t.a"], "m.b": []}, False), 3)
        replies[("modules", "ls")][1]["STATUS"] = "disabled"
        with patch("ksu.vector", side_effect=lambda _d, *a: replies[a]), redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile_vector(device, {"m.a": ["t.a"], "m.b": []}, False), 0)

    def test_uninstall_only_targets_present_packages(self):
        class Device(FakeDevice):
            def shell(self, *args):
                self.commands.append(args)
                return "package:a.b\npackage:c.d" if args[:3] == ("pm", "list", "packages") else ""
        device = Device([])
        with redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile_uninstall(device, {"x.y"}, False), 0)
            self.assertEqual(ksu.reconcile_uninstall(device, {"a.b"}, False), 3)
            self.assertEqual(ksu.reconcile_uninstall(device, {"a.b"}, True), 0)
        self.assertIn(("pm", "uninstall", "--user", "0", "a.b"), device.commands)

    def test_nuke_list_drift_and_validation(self):
        device = FakeDevice([])
        listed = "com.a.b /product/app/B/B.apk B\n"
        output = io.StringIO()
        with patch("ksu.deploy.root_shell", return_value=listed), redirect_stdout(output):
            self.assertEqual(ksu.reconcile_nuke(device, {"com.a.b"}, False), 0)
            self.assertEqual(ksu.reconcile_nuke(device, {"com.c.d"}, False), 3)
        self.assertIn("app nuker: remove com.c.d", output.getvalue())
        self.assertIn("app nuker: restore com.a.b", output.getvalue())
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "nuke.json"
            path.write_text('["com.android.shell"]')
            with self.assertRaises(ValueError):
                ksu.read_nuke(path)

    def test_detach_list_drift_and_validation(self):
        device = FakeDevice([])
        with patch("ksu.deploy.root_shell", return_value="drift"), redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile_detach(device, {"a.b"}, False), 3)
        with patch("ksu.deploy.root_shell", return_value="match"), redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile_detach(device, {"a.b"}, False), 0)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "detach.json"
            path.write_text('["bad name; rm -rf /"]')
            with self.assertRaises(ValueError):
                ksu.read_detach(path)

    def test_aurora_blacklist_roundtrip(self):
        xml = '<?xml version=\'1.0\' encoding=\'utf-8\' standalone=\'yes\' ?>\n<map>\n    <boolean name="X" value="true" />\n</map>\n'
        self.assertEqual(ksu.aurora_blacklist(xml), set())
        added = ksu.set_aurora_blacklist(xml, {"b.c", "a.b"})
        self.assertEqual(ksu.aurora_blacklist(added), {"a.b", "b.c"})
        self.assertIn('<boolean name="X"', added)
        replaced = ksu.set_aurora_blacklist(added, {"c.d"})
        self.assertEqual(ksu.aurora_blacklist(replaced), {"c.d"})
        self.assertEqual(replaced.count("PREFERENCE_BLACKLIST"), 1)
        self.assertEqual(ksu.aurora_blacklist(ksu.set_aurora_blacklist(replaced, set())), set())

    def test_omk_health(self):
        good = "\n".join(f'{s} = "{"ab" * 32}"' for s in ksu.OMK_SEEDS)
        with patch("ksu.deploy.root_shell", return_value=f"{good}\n@@\nrunning\n@@\n"), redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.check_omk(None), 0)
        output = io.StringIO()
        with patch("ksu.deploy.root_shell", return_value='root_kek_seed = ""\n@@\nstopped\n@@\nfatal startup error: x'), redirect_stdout(output):
            self.assertEqual(ksu.check_omk(None), 3)
        self.assertIn("root_kek_seed is not 32-byte hex", output.getvalue())
        self.assertIn("not running", output.getvalue())
        with patch("ksu.deploy.root_shell", return_value="absent"), redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.check_omk(None), 0)

    def test_hiding_drift_and_validation(self):
        device = FakeDevice([])
        hiding = {"features": {"kernel_umount": 1}, "susfs": {"spoof_uname": "1"}, "absentPaths": ["/data/adb/modules/disable"]}

        def shell(_device, *args):
            if args[0] == "cat":
                return "spoof_uname=0\nkernel_version='default'"
            return "yes"

        output = io.StringIO()
        with patch("ksu.ksu", return_value="Value: 0"), patch("ksu.deploy.root_shell", side_effect=shell), \
             patch("ksu.profile", return_value={"key": "com.android.shell", "allow_su": True, "stored": True}), redirect_stdout(output):
            self.assertEqual(ksu.reconcile_hiding(device, hiding, False), 3)
        self.assertIn("feature kernel_umount: 0 -> 1", output.getvalue())
        self.assertIn("susfs spoof_uname: 0 -> 1", output.getvalue())
        self.assertIn("remove /data/adb/modules/disable", output.getvalue())
        with patch("ksu.ksu", return_value="Value: 1"), \
             patch("ksu.deploy.root_shell", side_effect=lambda _d, *a: "spoof_uname=1" if a[0] == "cat" else "no"), \
             redirect_stdout(io.StringIO()):
            self.assertEqual(ksu.reconcile_hiding(device, hiding, False), 0)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "hiding.json"
            path.write_text(json.dumps({"susfs": {"x": "1; rm -rf /"}}))
            with self.assertRaises(ValueError):
                ksu.read_hiding(path)

    def test_adb_root_off_stores_shell_grant_first(self):
        device = FakeDevice([])
        output = io.StringIO()
        with patch("ksu.ksu", return_value="Value: 0"), \
             patch("ksu.profile", return_value={"key": "com.android.shell", "allow_su": False, "stored": False}), \
             redirect_stdout(output):
            self.assertEqual(ksu.reconcile_hiding(device, {"features": {"adb_root": 0}}, False), 3)
        self.assertIn("com.android.shell: store root grant", output.getvalue())

    def test_identity_mismatch_stops_before_root(self):
        device = FakeDevice([])
        with tempfile.TemporaryDirectory() as directory, patch("sys.argv", ["ksu.py", "--manifest", str(manifest(directory)), "--serial", "M1", "--identity", "ro.product.model=CPH2767", "plan"]), \
             patch("ksu.deploy.AdbDevice", return_value=device), patch("ksu.deploy.require_root") as root:
            device.shell = lambda *args: "wrong" if args[:1] == ("getprop",) else FakeDevice.shell(device, *args)
            with self.assertRaisesRegex(RuntimeError, "identity mismatch"):
                ksu.main()
        root.assert_not_called()


if __name__ == "__main__":
    unittest.main()
