#!/usr/bin/env python3
"""Converge R0's vendor tcapi state to a declared JSON over the Samba root shell.

    r0-vendor diff  [--secrets FILE]   read live values, print drift (default)
    r0-vendor apply [--secrets FILE]   set drifted values, commit, save, verify
    r0-vendor show                     print live values for managed keys

The transport is the Samba `magic script` trick: smb.conf gets a temporary
`magic script =` line, the uploaded script runs as root, smb.conf is
restored right after upload, and the script's log is polled for a marker.
The script never reboots (a reboot would drop SMB before restore).
"""

import argparse
import io
import json
import os
import re
import sys
import time
import uuid

from smb.SMBConnection import SMBConnection

DONE = "R0V_DONE"
# Vendor busybox printf prints nothing and tcapi is outside the default
# PATH, so reads use echo with a plain-text separator.
SEP = "@@R0V@@"
PATH = "export PATH=/userfs/bin:/usr/bin:/bin:/usr/sbin:/sbin"


def connect(a):
    c = SMBConnection(a.user, a.password, "PC", "1", domain="WORKGROUP",
                      use_ntlm_v2=False, is_direct_tcp=True)
    if not c.connect(a.host, 445, timeout=15):
        sys.exit(f"SMB connect to {a.host} failed (is en23 up with 192.168.1.100/24?)")
    return c


def get(c, share, path):
    b = io.BytesIO()
    c.retrieveFile(share, path, b)
    return b.getvalue().decode("utf-8", "replace")


def run_root(a, body, timeout=90.0):
    """Run `body` as root on the ONT. Returns its stdout+stderr."""
    tag = uuid.uuid4().hex[:8]
    name, log = f"r0v_{tag}.sh", f"/tmp/r0v_{tag}.log"
    script = (
        "#!/bin/sh\n"
        f"exec >{log} 2>&1\n"
        f"{PATH}\n"
        f"{body}\n"
        f"rm -f /tmp/{name}\n"
        f"echo {DONE}\n"
    )
    c = connect(a)
    orig = get(c, a.share, "/etc/samba/smb.conf")
    needle = f"[{a.share}]\npath = /\n"
    if needle not in orig:
        sys.exit(f"smb.conf has no '{a.share}' share at path / ; refusing")
    if "magic script" in orig:
        sys.exit("smb.conf already has a 'magic script' line (left over?); fix it first")
    try:
        c.storeFile(a.share, "/etc/samba/smb.conf",
                    io.BytesIO(orig.replace(needle, needle + f"magic script = {name}\n", 1).encode()))
        c.close()
        c = connect(a)
        c.storeFile(a.share, f"/tmp/{name}", io.BytesIO(script.encode()))
    finally:
        # Always put smb.conf back, on a fresh connection if this one died.
        try:
            c.storeFile(a.share, "/etc/samba/smb.conf", io.BytesIO(orig.encode()))
        except Exception:
            c = connect(a)
            c.storeFile(a.share, "/etc/samba/smb.conf", io.BytesIO(orig.encode()))
    try:
        end = time.time() + timeout
        out = ""
        while time.time() < end:
            time.sleep(1.5)
            try:
                out = get(c, a.share, log)
            except Exception:
                continue
            if DONE in out:
                break
        else:
            sys.exit(f"timed out waiting for {log}:\n{out}")
        for leftover in (log, f"/tmp/{name}.out"):
            try:
                c.deleteFiles(a.share, leftover)
            except Exception:
                pass
        if "magic script" in get(c, a.share, "/etc/samba/smb.conf"):
            print("WARNING: smb.conf still has a 'magic script' line", file=sys.stderr)
        return out.replace(DONE, "").strip()
    finally:
        c.close()


def q(s):
    return "'" + str(s).replace("'", "'\"'\"'") + "'"


def read_live(a, desired):
    lines = []
    for node, attrs in desired.items():
        for attr in attrs:
            lines.append(f"echo {q(node + SEP + attr + SEP)}\"$(tcapi get {q(node)} {q(attr)} 2>&1)\"")
    out = run_root(a, "\n".join(lines))
    live = {}
    for ln in out.splitlines():
        parts = ln.split(SEP)
        if len(parts) == 3:
            live.setdefault(parts[0], {})[parts[1]] = parts[2]
    return live


def drift(desired, live):
    return [(n, k, live.get(n, {}).get(k), v)
            for n, attrs in desired.items() for k, v in attrs.items()
            if live.get(n, {}).get(k) != v]


def load(a):
    desired = json.load(open(a.config))
    secret_keys = set()
    if a.secrets:
        if os.path.exists(a.secrets):
            secrets = json.load(open(a.secrets))
            # Optional SMB login, so the kit default need not be used.
            # Falls back to the managed Samba account itself.
            sa = secrets.get("Samba_Entry0", {})
            smb = secrets.pop("_smb", {})
            wan = secrets.pop("_wan", {})
            a.dhcp = secrets.pop("_dhcp", {})
            a.ppp_mac = a.ppp_mac or wan.get("ppp_mac")
            a.voice_mac = a.voice_mac or wan.get("voice_mac")
            a.user = (os.environ.get("R0_SMB_USER") or smb.get("user")
                      or sa.get("username") or a.user)
            a.password = (os.environ.get("R0_SMB_PASS") or smb.get("password")
                          or sa.get("Passwd") or a.password)
            for n, attrs in secrets.items():
                desired.setdefault(n, {}).update(attrs)
                secret_keys |= {(n, k) for k in attrs}
        else:
            print(f"note: no secrets at {a.secrets}; passwords/PSKs unmanaged", file=sys.stderr)
    if (a.user, a.password) == ("admin", "1234"):
        print("warning: using the kit's default SMB login admin/1234; set _smb in "
              "R0-vendor.age or R0_SMB_USER/R0_SMB_PASS", file=sys.stderr)
    if desired.get("Samba_Entry0", {}).get("Active") != "Yes":
        sys.exit("config must keep Samba_Entry0.Active = Yes (it is the deploy transport)")
    return desired, secret_keys


def show_drift(d, secret_keys):
    for n, k, old, new in d:
        if (n, k) in secret_keys:
            old, new = "<secret>", "<secret, changed>"
        print(f"  {n}.{k}: {old!r} -> {new!r}")


HOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "wan-mac-hook.sh")
HOOK_REMOTE = "/tmp/r0-wan-mac.sh"
HOOK_LOG = "/tmp/r0-wan-mac.log"
HOOK_PID = "/tmp/r0-wan-mac.pid"


def leases(dhcp):
    """udhcpd static_lease lines from {MAC: IP}. Rejects anything unsafe to embed in sh."""
    for mac, ip in dhcp.items():
        if not (re.fullmatch(r"([0-9a-f]{2}:){5}[0-9a-f]{2}", mac) and re.fullmatch(r"192\.168\.1\.\d{1,3}", ip)):
            sys.exit(f"_dhcp: bad reservation for {ip!r}")
    if len(set(dhcp.values())) != len(dhcp):
        sys.exit("_dhcp: the same address is reserved twice")
    return "\n".join(f"static_lease {mac} {ip}" for mac, ip in dhcp.items())


def hook(a):
    """(Re)start the WAN MAC watchdog on the ONT. Lives in /tmp: rerun after a reboot."""
    if not (a.ppp_mac and a.voice_mac):
        sys.exit("no WAN MACs: set _wan.ppp_mac/voice_mac in R0-vendor.age or R0_PPP_MAC/R0_VOICE_MAC")
    script = open(a.hook_script).read()
    for k, v in {"PPP_IF": a.ppp_if, "VOICE_IF": a.voice_if,
                 "PPP_MAC": a.ppp_mac.upper(), "VOICE_MAC": a.voice_mac.upper(),
                 "DHCP_LEASES": leases(a.dhcp)}.items():
        script = script.replace(f"@{k}@", v)
    body = "\n".join([
        f"cat > {HOOK_REMOTE}.new <<'R0V_HOOK_EOF'",
        script.rstrip("\n"),
        "R0V_HOOK_EOF",
        # This sh lacks some syntax. Keep the running hook if it can't parse the new one.
        f"if sh -n {HOOK_REMOTE}.new; then",
        f"[ -f {HOOK_PID} ] && kill $(cat {HOOK_PID}) 2>/dev/null",
        f"mv {HOOK_REMOTE}.new {HOOK_REMOTE}",
        f"chmod 700 {HOOK_REMOTE}",
        f"sh {HOOK_REMOTE} > {HOOK_LOG} 2>&1 < /dev/null &",
        f"echo $! > {HOOK_PID}",
        "sleep 2",
        f"[ -d /proc/$(cat {HOOK_PID}) ] && echo started pid $(cat {HOOK_PID})",
        "fi",
    ])
    out = run_root(a, body)
    print(out)
    if "started pid" not in out:
        sys.exit("hook did not start")


def hook_status(a):
    print(run_root(a, "\n".join([
        f"p=$(cat {HOOK_PID} 2>/dev/null); [ -n \"$p\" ] && [ -d /proc/$p ] && echo \"hook: running ($p)\" || echo 'hook: NOT running'",
        f"ifconfig {a.ppp_if} | grep HWaddr",
        "ifconfig ppp0 2>/dev/null | grep 'inet addr' || echo 'ppp0: down'",
        "tcapi get Wan_PVC0_Entry0 ConnectionError",
        "echo \"dhcp: $(grep -c '^static_lease' /etc/udhcpd.conf) reservation(s) active\"",
        f"cat {HOOK_LOG} 2>/dev/null",
    ])))


def main():
    p = argparse.ArgumentParser(prog="r0-vendor")
    p.add_argument("mode", nargs="?", default="diff", choices=["diff", "apply", "show", "hook", "hook-status"])
    p.add_argument("--config", required=True)
    p.add_argument("--secrets")
    p.add_argument("--host", default=os.environ.get("R0_HOST", "192.168.1.1"))
    p.add_argument("--share", default="Samba_Share")
    p.add_argument("--user", default=os.environ.get("R0_SMB_USER", "admin"))
    p.add_argument("--password", default=os.environ.get("R0_SMB_PASS", "1234"))
    p.add_argument("--yes", action="store_true", help="apply without prompting")
    # WAN MAC hook: Excitel binds PPPoE to stock firmware's base MAC + 2.
    p.add_argument("--hook-script", default=HOOK)
    p.add_argument("--ppp-if", default="nas0_0")
    p.add_argument("--voice-if", default="nas3_0")
    # MACs are private: they come from `_wan` in R0-vendor.age (or env).
    p.add_argument("--ppp-mac", default=os.environ.get("R0_PPP_MAC"))
    p.add_argument("--voice-mac", default=os.environ.get("R0_VOICE_MAC"))
    a = p.parse_args()

    a.dhcp = {}
    desired, secret_keys = load(a)
    if a.mode == "hook":
        return hook(a)
    if a.mode == "hook-status":
        return hook_status(a)
    live = read_live(a, desired)

    if a.mode == "show":
        for n, attrs in live.items():
            for k, v in attrs.items():
                print(f"{n}.{k} = {'<secret>' if (n, k) in secret_keys else repr(v)}")
        return

    d = drift(desired, live)
    if not d:
        print("R0 vendor config: no drift")
        return
    print(f"R0 vendor config: {len(d)} value(s) differ")
    show_drift(d, secret_keys)
    if a.mode == "diff":
        sys.exit(1)

    if not a.yes and input("Apply? This writes the shared romfile (both banks). [y/N] ").lower() != "y":
        sys.exit("aborted")
    nodes = sorted({n for n, *_ in d})
    body = "\n".join(
        [f"tcapi set {q(n)} {q(k)} {q(v)}" for n, k, _, v in d]
        + [f"tcapi commit {q(n)}" for n in nodes]
        + ["tcapi save"]
    )
    print(run_root(a, body, timeout=300.0) or "(no output)")

    rest = drift(desired, read_live(a, desired))
    if rest:
        print("still drifting after apply:")
        show_drift(rest, secret_keys)
        sys.exit(1)
    print("applied and verified")
    # A WAN commit resets nas0_0's MAC; make sure the watchdog is there to fix it.
    hook(a)


if __name__ == "__main__":
    main()
