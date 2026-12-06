"""Import an existing wgcf profile without storing credentials in Nix or argv."""

import argparse
import base64
import configparser
import ipaddress
import json
from pathlib import Path
import shlex
import subprocess


def configuration(profile, port):
    parser = configparser.ConfigParser(interpolation=None)
    parser.read_string(profile)
    interface, peer = parser["Interface"], parser["Peer"]
    if peer["Endpoint"] != "engage.cloudflareclient.com:2408":
        raise ValueError("expected the wgcf Cloudflare WARP endpoint")
    private_key, public_key = interface["PrivateKey"], peer["PublicKey"]
    if any(len(base64.b64decode(key, validate=True)) != 32 for key in (private_key, public_key)):
        raise ValueError("invalid WireGuard key length")
    addresses = [str(ipaddress.ip_interface(addr.strip())) for addr in interface["Address"].split(",")]
    return {
        "log": {"level": "warn"},
        "inbounds": [
            {"type": "redirect", "tag": tag, "listen": addr, "listen_port": port}
            for tag, addr in (("v4", "127.0.0.1"), ("v6", "::1"))
        ] + [{"type": "socks", "tag": "health", "listen": "127.0.0.1", "listen_port": port + 1}],
        "endpoints": [{
            "type": "wireguard", "tag": "warp", "system": False, "mtu": 1280,
            "address": addresses, "private_key": private_key,
            "peers": [{
                "address": "162.159.192.1", "port": 2408, "public_key": public_key,
                "allowed_ips": ["0.0.0.0/0", "::/0"],
            }],
        }],
        "route": {"final": "warp"},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("profile", type=Path)
    args = parser.parse_args()
    try:
        if args.profile.stat().st_mode & 0o077:
            raise ValueError("the wgcf profile must be private (chmod 600)")
        body = json.dumps(configuration(args.profile.read_text(), args.port))
    except (OSError, ValueError, KeyError, configparser.Error):
        parser.error("expected a private (chmod 600) valid wgcf profile")
    script = """
        set -e
        [ "$(getprop ro.product.model)" = CPH2767 ]
        [ "$(getprop ro.product.device)" = OP612DL1 ]
        umask 077
        state=/data/adb/m1-warp
        [ ! -L "$state" ]
        mkdir -p "$state"
        chmod 0700 "$state"
        tmp=$(mktemp "$state/config.XXXXXX")
        trap 'rm -f "$tmp"' EXIT
        cat > "$tmp"
        mv -f "$tmp" "$state/config.json"
    """
    subprocess.run(["adb", "-s", args.serial, "shell", "-T", "su -c " + shlex.quote(script)],
                   input=body, text=True, check=True)
    print("WARP profile installed in root-only device storage; restart the pilot or reboot to activate it.")


if __name__ == "__main__":
    main()
