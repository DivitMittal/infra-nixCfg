"""Install a Mullvad or Proton WireGuard profile without putting the key in Nix."""

import argparse
import base64
import configparser
import ipaddress
import json
from pathlib import Path
import shlex
import subprocess


PORTS = {"proton": 19881, "mullvad": 19883}


def split_endpoint(value):
    if value.startswith("["):
        host, _, port = value[1:].partition("]:")
    else:
        host, _, port = value.rpartition(":")
    if not host or not port.isdigit():
        raise ValueError("peer endpoint must be host:port")
    return host, int(port)


def configuration(profile, port):
    parser = configparser.ConfigParser(interpolation=None)
    parser.read_string(profile)
    interface, peer = parser["Interface"], parser["Peer"]
    private_key, public_key = interface["PrivateKey"], peer["PublicKey"]
    if any(len(base64.b64decode(key, validate=True)) != 32 for key in (private_key, public_key)):
        raise ValueError("invalid WireGuard key length")
    addresses = [str(ipaddress.ip_interface(addr.strip())) for addr in interface["Address"].split(",")]
    host, peer_port = split_endpoint(peer["Endpoint"].strip())
    mtu = int(interface["MTU"]) if "MTU" in interface else 1280
    # DNS from the profile is ignored. Android and Shellscaled keep their resolvers.
    return {
        "log": {"level": "warn"},
        "inbounds": [
            {"type": "redirect", "tag": tag, "listen": addr, "listen_port": port}
            for tag, addr in (("v4", "127.0.0.1"), ("v6", "::1"))
        ] + [{"type": "socks", "tag": "health", "listen": "127.0.0.1", "listen_port": port + 1}],
        "endpoints": [{
            "type": "wireguard", "tag": "exit", "system": False, "mtu": mtu,
            "address": addresses, "private_key": private_key,
            "peers": [{
                "address": host, "port": peer_port, "public_key": public_key,
                "allowed_ips": ["0.0.0.0/0", "::/0"],
            }],
        }],
        "route": {"final": "exit"},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--provider", choices=PORTS, required=True)
    parser.add_argument("profile", type=Path)
    args = parser.parse_args()
    try:
        if args.profile.stat().st_mode & 0o077:
            raise ValueError("the profile must be private (chmod 600)")
        body = json.dumps(configuration(args.profile.read_text(), PORTS[args.provider]))
    except (OSError, ValueError, KeyError, configparser.Error):
        parser.error("expected a private (chmod 600) WireGuard profile with one peer")
    script = f"""
        set -e
        [ "$(getprop ro.product.model)" = CPH2767 ]
        [ "$(getprop ro.product.device)" = OP612DL1 ]
        umask 077
        state=/data/adb/m1-{args.provider}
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
    print("Exit profile installed in root-only device storage. Restart the module or reboot to use it.")


if __name__ == "__main__":
    main()
