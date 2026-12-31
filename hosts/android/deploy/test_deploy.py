"""Device-free checks for the shared Android deploy sequence."""

import unittest
from unittest.mock import patch

import deploy


def tools_for(device):
    return {name: f"/tools/{name}" for name, *_rest in deploy.STEPS[device]}


class SequenceTest(unittest.TestCase):
    def test_b1_plan_is_read_only_and_ordered(self):
        ran = []
        code = deploy.run("B1", "plan", "SERIAL", ".", tools_for("B1"), lambda argv: ran.append(argv) or 0)
        self.assertEqual(code, 0)
        self.assertEqual([argv[0] for argv in ran], [
            "/tools/device", "/tools/magisk", "/tools/keyboard", "/tools/syncthing", "/tools/koreader"
        ])
        self.assertEqual(ran[0][-2:], ["--serial", "SERIAL"])
        self.assertIn("plan", ran[0])
        self.assertEqual(ran[-1][-3:], ["--verify", "--serial", "SERIAL"])

    def test_m1_android_uses_flake_fragment(self):
        ran = []
        deploy.run("M1", "apply", "SERIAL", "/repo", tools_for("M1"), lambda argv: ran.append(argv) or 0)
        self.assertEqual(ran[0], ["/tools/android", "switch", "--flake", "/repo#M1", "--serial", "SERIAL"])
        self.assertNotIn("/tools/syncthing", [argv[0] for argv in ran])
        self.assertNotIn("apply", ran[-1])

    def test_b1_apply_pairs_syncthing_with_l1(self):
        ran = []
        deploy.run("B1", "apply", "SERIAL", ".", tools_for("B1"), lambda argv: ran.append(argv) or 0)
        self.assertIn(["/tools/syncthing", "apply", "--pair-local", "L1", "--serial", "SERIAL"], ran)

    def test_e1_has_only_android_settings(self):
        ran = []
        deploy.run("E1", "plan", "SERIAL", ".", tools_for("E1"), lambda argv: ran.append(argv) or 3)
        self.assertEqual(ran, [["/tools/android", "plan", "--flake", ".#E1", "--serial", "SERIAL"]])

    def test_pending_is_preserved_and_failure_stops(self):
        calls = {"n": 0}

        def execute(_argv):
            calls["n"] += 1
            return 3 if calls["n"] == 1 else 0

        self.assertEqual(deploy.run("B1", "plan", "S", ".", tools_for("B1"), execute), 3)

        def fail(argv):
            if "magisk" in argv[0]:
                return 1
            return 0

        ran = []

        def stop(argv):
            ran.append(argv[0])
            return fail(argv)

        self.assertEqual(deploy.run("B1", "apply", "S", ".", tools_for("B1"), stop), 1)
        self.assertEqual(ran, ["/tools/device", "/tools/magisk"])

    def test_rejects_a_flake_fragment(self):
        with patch("sys.stderr"):
            with self.assertRaises(SystemExit):
                deploy.main(["--device", "B1", "--serial", "S", "--flake", ".#B1", "--tool", "device=/t"])


if __name__ == "__main__":
    unittest.main()
