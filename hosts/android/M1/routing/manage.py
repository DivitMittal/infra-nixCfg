"""Check or seed the inactive M1 MultiRoute scenario. Never overwrite preferences."""

import argparse
import json
import shlex
import subprocess
import xml.etree.ElementTree as ET

from china import prepare

APP = 'io.github.linoleic.multiroute'
PREFS = f'/data/user/0/{APP}/shared_prefs'
FILE = 'multiroute_scenarios.xml'


def desired(interface):
    empty = {'format': 'multiroute-config', 'version': 3, 'assignments': {},
             'scenarios': {'profiles': [], 'manualIds': [], 'mode': 'auto'}}
    profiles = prepare(empty, interface)['scenarios']['profiles']
    root = ET.Element('map')
    ET.SubElement(root, 'string', name='profiles').text = json.dumps(profiles)
    return ET.tostring(root, encoding='unicode'), profiles[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--interface', required=True)
    parser.add_argument('action', choices=['check', 'apply'])
    args = parser.parse_args()
    xml, plan = desired(args.interface)

    def root(script, data=''):
        return subprocess.run(['adb', '-s', args.serial, 'shell', '-T', 'su -c ' + shlex.quote(
            f'set -e\ncd {PREFS}\n' + script)], input=data, text=True,
            check=True, stdout=subprocess.PIPE).stdout

    def current():
        return root(f'if test -f {FILE}; then cat {FILE}; fi')

    def verify(value):
        if not value:
            raise SystemExit('MultiRoute plan not installed')
        profiles = ET.fromstring(value).findtext("string[@name='profiles']", '[]')
        if plan not in json.loads(profiles):
            raise SystemExit('Scenario differs. Refusing to replace existing settings.')
        print('MultiRoute scenario matches')

    before = current()
    if before or args.action == 'check':
        return verify(before)
    root(f'''[ "$(getprop ro.product.device)" = OP612DL1 ]
        dumpsys package {APP} | grep 'versionName=1[.]16[.]2$' >/dev/null
        ip link show {args.interface} >/dev/null
        test ! -e {FILE}.bak
        test ! -e multiroute_rules.xml.bak
    ''')
    if len(ET.fromstring(root('cat multiroute_rules.xml'))):
        raise SystemExit('Existing rules: use the export workflow instead')
    root(f'am force-stop --user 0 {APP}')
    try:
        root(f'''test ! -e {FILE}.bak
            test ! -e {FILE}
            test ! -e multiroute_rules.xml.bak
            grep -qx '<map />' multiroute_rules.xml
            tmp=$(mktemp .m1.XXXXXX)
            trap 'rm -f "$tmp"' EXIT
            cat > "$tmp"
            chown "$(stat -c %u:%g multiroute_rules.xml)" "$tmp"
            chmod 660 "$tmp"
            chcon "$(ls -Z multiroute_rules.xml | awk '{{print $1}}')" "$tmp"
            ln "$tmp" {FILE}
        ''', xml)
    finally:
        root(f'am start -W --user 0 -n {APP}/com.multiroute.MainActivity')
    verify(current())


if __name__ == '__main__':
    main()
