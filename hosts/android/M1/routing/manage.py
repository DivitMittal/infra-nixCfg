"""Reconcile the Nix-owned manual scenario on MultiRoute 1.16.2."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shlex
import subprocess
import xml.etree.ElementTree as ET

APP = 'io.github.linoleic.multiroute'
PREFS = f'/data/user/0/{APP}/shared_prefs'
FILE = 'multiroute_scenarios.xml'


def reconcile(before, plan):
    tree = ET.fromstring(before or '<map/>')
    profiles = tree.find("string[@name='profiles']")
    if profiles is None:
        profiles = ET.SubElement(tree, 'string', name='profiles')
    entries = json.loads(profiles.text or '[]')
    owned = [p for p in entries if p['id'] == plan['id']]
    if owned == [plan]:
        return before
    # Never rewrite an active profile, unknown preference types or user plans.
    if len(tree) != 1 or entries != owned or len(owned) > 1:
        raise SystemExit('Other scenario state present. Refusing to overwrite it.')
    profiles.text = json.dumps([plan])
    return ET.tostring(tree)


def check_modules(root, policy):
    for name in policy['kernelModules']:
        path = shlex.quote('/data/adb/modules/' + name)
        root(f'test -d {path}; test ! -e {path}/disable; test ! -e {path}/remove')
    grant = json.loads(root(f'/data/adb/ksud profile get {APP}'))
    modules = json.loads(root('/data/adb/lspd/cli --json modules ls'))['data']
    scopes = json.loads(root(f'/data/adb/lspd/cli --json scope ls {APP}'))['data']
    if not grant['allow_su'] or not any(m['PACKAGE'] == APP and m['STATUS'] == 'enabled'
                                        and m['UID'] == grant['uid'] for m in modules):
        raise SystemExit('MultiRoute root or Vector enablement drift. Review m1-ksu plan.')
    if {(s['APP_PACKAGE'], s['USER_ID']) for s in scopes} != {(p, 0) for p in policy['scopes']}:
        raise SystemExit('Vector scope drift. Review m1-ksu plan.')
    print('KernelSU modules, MultiRoute grant and Vector scopes match')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--policy', type=Path, required=True)
    parser.add_argument('action', choices=['plan', 'check', 'apply'])
    args = parser.parse_args()
    policy = json.loads(args.policy.read_text())
    plan = policy['profile']
    interface = policy['interface']
    if policy['module'] != APP or not re.fullmatch(r'wlan[0-9]+', interface):
        parser.error('Expected M1 MultiRoute Wi-Fi policy')

    def root(script, data=b''):
        command = f'set -e\ncd {PREFS}\n' + script
        return subprocess.run(['adb', '-s', args.serial, 'shell', '-T', 'su -c ' + shlex.quote(command)],
                              input=data, check=True, stdout=subprocess.PIPE).stdout

    root(f'''[ "$(getprop ro.product.device)" = OP612DL1 ]
        [ "$(getprop ro.product.model)" = CPH2767 ]
        dumpsys package {APP} | grep 'versionName=1[.]16[.]2$' >/dev/null
        ip link show {interface} >/dev/null
        test ! -e {FILE}.bak
        test ! -e multiroute_rules.xml.bak
    ''')
    check_modules(root, policy)
    before = root(f'if test -f {FILE}; then cat {FILE}; fi')
    after = reconcile(before, plan)
    if before == after:
        print('MultiRoute scenario matches')
        return
    if args.action != 'apply':
        print('Pending manual scenario:', plan['name'])
        raise SystemExit(int(args.action == 'check'))
    guard = f'test ! -e {FILE}'
    if before:
        guard = f'sha256sum {FILE} | grep ^{hashlib.sha256(before).hexdigest()} >/dev/null'
    root(f'am force-stop --user 0 {APP}')
    try:
        root(f'''test ! -e {FILE}.bak
            test ! -e multiroute_rules.xml.bak
            grep -qx '<map />' multiroute_rules.xml
            tmp=$(mktemp .m1.XXXXXX)
            trap 'rm -f "$tmp"' EXIT
            cat > "$tmp"
            chown "$(stat -c %u:%g multiroute_rules.xml)" "$tmp"
            chmod 660 "$tmp"
            chcon "$(ls -Z multiroute_rules.xml | awk '{{print $1}}')" "$tmp"
            {guard}
            mv "$tmp" {FILE}
        ''', after)
    finally:
        root(f'am start -W --user 0 -n {APP}/com.multiroute.MainActivity')
    if root(f'cat {FILE}') != after:
        raise SystemExit('Scenario readback failed')
    print('MultiRoute scenario applied')


if __name__ == '__main__':
    main()
