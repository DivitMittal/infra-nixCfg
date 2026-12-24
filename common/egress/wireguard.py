"""Turn a wg-quick profile into a sing-box `endpoints` fragment on stdout.

usage: wireguard.py PROVIDER PROFILE [PRIVATE_KEY_FILE]
"""

import base64
import configparser
import ipaddress
import json
from pathlib import Path
import sys


def split_endpoint(value):
    if value.startswith("["):
        host, _, port = value[1:].partition("]:")
    else:
        host, _, port = value.rpartition(":")
    if not host or not port.isdigit():
        raise ValueError("peer endpoint must be host:port")
    return host, int(port)


def fragment(provider, profile, private_key=None):
    parser = configparser.ConfigParser(interpolation=None)
    parser.read_string(profile)
    interface, peer = parser["Interface"], parser["Peer"]
    private_key = private_key or interface["PrivateKey"]
    public_key = peer["PublicKey"]
    if any(len(base64.b64decode(key, validate=True)) != 32 for key in (private_key, public_key)):
        raise ValueError("invalid WireGuard key length")
    addresses = [str(ipaddress.ip_interface(addr.strip())) for addr in interface["Address"].split(",")]
    host, port = split_endpoint(peer["Endpoint"].strip())
    endpoint = {
        "type": "wireguard",
        "tag": provider,
        "system": False,
        "mtu": int(interface.get("MTU", 1280)),
        "address": addresses,
        "private_key": private_key,
        "peers": [{
            "address": host,
            "port": port,
            "public_key": public_key,
            "allowed_ips": ["0.0.0.0/0", "::/0"],
        }],
    }
    if "PresharedKey" in peer:
        endpoint["peers"][0]["pre_shared_key"] = peer["PresharedKey"]
    if "PersistentKeepalive" in peer:
        endpoint["peers"][0]["persistent_keepalive_interval"] = int(peer["PersistentKeepalive"])
    # Profile DNS is ignored: sing-box resolves over TLS through the tunnel.
    return {"endpoints": [endpoint]}


def main(provider, profile, key_file=None):
    try:
        key = Path(key_file).read_text().strip() if key_file else None
        return json.dumps(fragment(provider, Path(profile).read_text(), key))
    except (OSError, ValueError, KeyError, configparser.Error) as error:
        # Never print the profile: KeyError and ValueError here name fields only.
        sys.exit(f"{provider}: expected a WireGuard profile with one peer ({type(error).__name__})")


if __name__ == "__main__":
    print(main(*sys.argv[1:]))
