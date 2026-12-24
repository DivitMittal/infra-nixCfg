"""Install a WireGuard profile for one m1_exit provider without putting keys in Nix.

The profile becomes a sing-box `endpoints` fragment at /data/adb/m1-exit/<provider>.json.
The module merges it with its Nix-generated config at start. The profile is
secrets/network/M1-<provider>-profile.age in infra-nixCfg-secrets, decrypted here with
the agenix identity, or a private file given on the command line.
"""

import argparse
import base64
import configparser
import ipaddress
import json
from pathlib import Path
import shlex
import subprocess

PROVIDERS = ("warp", "proton", "mullvad")


def split_endpoint(value):
    if value.startswith("["):
        host, _, port = value[1:].partition("]:")
    else:
        host, _, port = value.rpartition(":")
    if not host or not port.isdigit():
        raise ValueError("peer endpoint must be host:port")
    return host, int(port)


def fragment(provider, profile):
    parser = configparser.ConfigParser(interpolation=None)
    parser.read_string(profile)
    interface, peer = parser["Interface"], parser["Peer"]
    private_key, public_key = interface["PrivateKey"], peer["PublicKey"]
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
    # Profile DNS is ignored: the module resolves over TLS through the tunnel.
    return {"endpoints": [endpoint]}


def read_profile(args):
    if args.profile:
        if args.profile.stat().st_mode & 0o077:
            raise ValueError("the profile must be private (chmod 600)")
        return args.profile.read_text()
    secret = args.secrets / f"M1-{args.provider}-profile.age"
    if not secret.exists():
        raise SystemExit(f"{secret.name} is not in infra-nixCfg-secrets. Mint it first (README, M1 egress).")
    return subprocess.run(["age", "-d", "-i", str(args.identity), str(secret)],
                          stdout=subprocess.PIPE, text=True, check=True).stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--provider", choices=PROVIDERS, required=True)
    parser.add_argument("--secrets", type=Path, required=True, help="secrets/network in infra-nixCfg-secrets")
    parser.add_argument("--identity", type=Path, default=Path.home() / ".ssh/agenix/id_mlkem")
    parser.add_argument("profile", type=Path, nargs="?")
    args = parser.parse_args()
    try:
        body = json.dumps(fragment(args.provider, read_profile(args)))
    except (OSError, ValueError, KeyError, configparser.Error, subprocess.CalledProcessError) as error:
        # Never print the profile: KeyError and ValueError here name fields only.
        parser.error(f"expected a WireGuard profile with one peer ({type(error).__name__}): {args.provider}")
    script = f"""
        set -e
        [ "$(getprop ro.product.model)" = CPH2767 ]
        [ "$(getprop ro.product.device)" = OP612DL1 ]
        umask 077
        state=/data/adb/m1-exit
        [ ! -L "$state" ]
        mkdir -p "$state"
        chmod 0700 "$state"
        tmp=$(mktemp "$state/.{args.provider}.XXXXXX")
        trap 'rm -f "$tmp"' EXIT
        cat > "$tmp"
        mv -f "$tmp" "$state/{args.provider}.json"
    """
    subprocess.run(["adb", "-s", args.serial, "shell", "-T", "su -c " + shlex.quote(script)],
                   input=body, text=True, check=True)
    print(f"{args.provider} profile installed. Use it with `su -c egress {args.provider}` on the phone.")


if __name__ == "__main__":
    main()
