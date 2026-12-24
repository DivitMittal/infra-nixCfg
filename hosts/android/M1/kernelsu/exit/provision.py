"""Install a WireGuard profile for one m1_exit provider without putting keys in Nix.

The profile becomes a sing-box `endpoints` fragment at /data/adb/m1-exit/<provider>.json.
The module merges it with its Nix-generated config at start. The profile is
secrets/network/M1-<provider>-profile.age in infra-nixCfg-secrets, decrypted here with
the agenix identity, or a private file given on the command line.
"""

import argparse
import configparser
import json
from pathlib import Path
import shlex
import subprocess

from wireguard import fragment  # common/egress, on PYTHONPATH

PROVIDERS = ("warp", "proton", "mullvad")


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
