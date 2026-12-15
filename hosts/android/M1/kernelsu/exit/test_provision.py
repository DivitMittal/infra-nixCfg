import base64
import json
import shlex
import unittest
from unittest.mock import patch

from provision import configuration, main


KEY = base64.b64encode(bytes(32)).decode()
PROFILE = f"""[Interface]
PrivateKey = {KEY}
Address = 10.2.0.2/32
MTU = 1280
DNS = 10.2.0.1
[Peer]
PublicKey = {KEY}
Endpoint = 185.159.157.1:51820
"""


class ProvisionTests(unittest.TestCase):
    @patch("provision.subprocess.run")
    @patch("provision.Path.read_text", return_value=PROFILE)
    @patch("provision.Path.stat")
    def test_provider_selects_storage_and_ports(self, stat, read, run):
        stat.return_value.st_mode = 0o600
        for provider, port in (("proton", 19881), ("mullvad", 19883)):
            argv = ["provision.py", "--serial", "M1", "--provider", provider, "wg.conf"]
            with self.subTest(provider=provider), patch("sys.argv", argv), patch("builtins.print"):
                main()
                command = run.call_args.args[0]
                self.assertIn(f"state=/data/adb/m1-{provider}", shlex.split(command[-1])[-1].split())
                self.assertNotIn(KEY, str(command))
                config = json.loads(run.call_args.kwargs["input"])
                self.assertEqual([i["listen_port"] for i in config["inbounds"]], [port, port, port + 1])

    @patch("provision.subprocess.run")
    def test_requires_known_provider(self, run):
        for flags in ([], ["--provider", "unknown"], ["--provider", "proton", "--port", "1234"]):
            argv = ["provision.py", "--serial", "M1", *flags, "wg.conf"]
            with patch("sys.argv", argv), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                main()
            self.assertEqual(error.exception.code, 2)
        run.assert_not_called()

    def test_profile_becomes_a_userspace_peer(self):
        config = configuration(PROFILE, 19881)
        endpoint = config["endpoints"][0]
        self.assertEqual(config["route"]["final"], "exit")
        self.assertFalse(endpoint["system"])
        self.assertEqual(endpoint["mtu"], 1280)
        self.assertEqual(endpoint["peers"][0]["address"], "185.159.157.1")
        self.assertEqual(endpoint["peers"][0]["port"], 51820)
        self.assertNotIn("dns", config)

    def test_accepts_a_bracketed_ipv6_endpoint(self):
        config = configuration(PROFILE.replace("185.159.157.1:51820", "[2a03:1b20:6:f011::f001]:51820"), 19881)
        self.assertEqual(config["endpoints"][0]["peers"][0]["address"], "2a03:1b20:6:f011::f001")
        self.assertEqual(config["endpoints"][0]["peers"][0]["port"], 51820)

    def test_rejects_a_short_key(self):
        with self.assertRaises(ValueError):
            configuration(PROFILE.replace(KEY, "aaaa"), 19881)
