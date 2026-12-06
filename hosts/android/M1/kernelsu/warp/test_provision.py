import base64
import unittest

from provision import configuration


KEY = base64.b64encode(bytes(32)).decode()
PROFILE = f"""[Interface]
PrivateKey = {KEY}
Address = 172.16.0.2/32, 2606:4700:110::1/128
[Peer]
PublicKey = {KEY}
Endpoint = engage.cloudflareclient.com:2408
"""


class ProvisionTests(unittest.TestCase):
    def test_profile_generates_loopback_only_redirects(self):
        config = configuration(PROFILE, 19879)
        self.assertEqual([entry["listen"] for entry in config["inbounds"]], ["127.0.0.1", "::1", "127.0.0.1"])
        self.assertEqual(config["inbounds"][2]["listen_port"], 19880)
        self.assertEqual(config["route"]["final"], "warp")
        self.assertFalse(config["endpoints"][0]["system"])

    def test_rejects_unexpected_provider(self):
        with self.assertRaises(ValueError):
            configuration(PROFILE.replace("engage.cloudflareclient.com", "example.org"), 19879)
