import base64
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from provision import main
from wireguard import fragment, main as convert


KEY = base64.b64encode(bytes(32)).decode()
OTHER_KEY = base64.b64encode(bytes([1] * 32)).decode()
PROFILE = f"""[Interface]
PrivateKey = {KEY}
Address = 10.2.0.2/32, 2a07:b944::2:2/128
MTU = 1280
DNS = 10.2.0.1
[Peer]
PublicKey = {KEY}
Endpoint = 185.159.157.1:51820
"""


class FragmentTests(unittest.TestCase):
    def test_profile_becomes_tagged_endpoint(self):
        endpoint, = fragment("proton", PROFILE)["endpoints"]
        self.assertEqual(endpoint["tag"], "proton")
        self.assertFalse(endpoint["system"])
        self.assertEqual(endpoint["address"], ["10.2.0.2/32", "2a07:b944::2:2/128"])
        self.assertEqual(endpoint["peers"][0]["address"], "185.159.157.1")
        self.assertEqual(endpoint["peers"][0]["port"], 51820)
        self.assertNotIn("dns", json.dumps(endpoint).lower().replace("10.2.0.1", ""))

    def test_bracketed_ipv6_endpoint_and_preshared_key(self):
        profile = PROFILE.replace("185.159.157.1:51820", "[2a03:1b20:6:f011::f001]:51820")
        profile += f"PresharedKey = {KEY}\n"
        peer = fragment("mullvad", profile)["endpoints"][0]["peers"][0]
        self.assertEqual(peer["address"], "2a03:1b20:6:f011::f001")
        self.assertEqual(peer["pre_shared_key"], KEY)

    def test_rejects_short_key(self):
        with self.assertRaises(ValueError):
            fragment("warp", PROFILE.replace(KEY, "aaaa"))

    def test_takes_the_private_key_from_its_own_file(self):
        with tempfile.TemporaryDirectory() as directory:
            profile, key = Path(directory, "warp.conf"), Path(directory, "key")
            profile.write_text(PROFILE.replace(f"PrivateKey = {KEY}\n", ""))
            key.write_text(OTHER_KEY + "\n")
            endpoint, = json.loads(convert("warp", profile, key))["endpoints"]
            self.assertEqual(endpoint["private_key"], OTHER_KEY)
            with self.assertRaisesRegex(SystemExit, r"warp: .*\(KeyError\)$"):
                convert("warp", profile)

    @patch("provision.subprocess.run")
    @patch("provision.Path.read_text", return_value=PROFILE)
    @patch("provision.Path.stat")
    def test_writes_provider_fragment(self, stat, _read, run):
        stat.return_value.st_mode = 0o600
        for provider in ("warp", "proton", "mullvad"):
            argv = ["provision.py", "--serial", "M1", "--provider", provider, "--secrets", "s", "wg.conf"]
            with self.subTest(provider=provider), patch("sys.argv", argv), patch("builtins.print"):
                main()
                script = run.call_args.args[0][-1]
                self.assertIn(f'"$state/{provider}.json"', script)
                self.assertIn("state=/data/adb/m1-exit", script)
                self.assertEqual(json.loads(run.call_args.kwargs["input"])["endpoints"][0]["tag"], provider)

    @patch("provision.subprocess.run")
    @patch("provision.Path.exists", return_value=True)
    def test_decrypts_the_agenix_profile_by_default(self, _exists, run):
        run.return_value.stdout = PROFILE
        argv = ["p", "--serial", "M1", "--provider", "proton", "--secrets", "/s", "--identity", "/id"]
        with patch("sys.argv", argv), patch("builtins.print"):
            main()
        self.assertEqual(run.call_args_list[0].args[0], ["age", "-d", "-i", "/id", "/s/M1-proton-profile.age"])
        self.assertEqual(json.loads(run.call_args_list[1].kwargs["input"])["endpoints"][0]["tag"], "proton")

    def test_reports_a_profile_that_was_never_minted(self):
        argv = ["p", "--serial", "M1", "--provider", "proton", "--secrets", "/nonexistent"]
        with patch("sys.argv", argv), patch("sys.stderr"), self.assertRaises(SystemExit):
            main()

    @patch("provision.Path.stat")
    def test_refuses_readable_profile(self, stat):
        stat.return_value.st_mode = 0o644
        with patch("sys.argv", ["p", "--serial", "M1", "--provider", "proton", "--secrets", "s", "wg.conf"]), \
                patch("sys.stderr"), self.assertRaises(SystemExit):
            main()
