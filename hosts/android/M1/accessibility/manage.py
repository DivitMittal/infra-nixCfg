"""Keep M1's declared accessibility services on.

MacroDroid's "keep accessibility services running" (its `accessibility_services_to_keep_running`
pref) rewrites secure/enabled_accessibility_services to that saved list whenever it
changes, which switches every other service off. The list is only read back from the
pref, so editing it on the device is not enough while MacroDroid runs: it flushes its
in-memory copy over the file. apply disables the package, removes the pref (which turns
the feature off), re-enables it and then writes the declared services.
"""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shlex
import subprocess

APP = 'com.arlosoft.macrodroid'
PREFS = f'/data/user/0/{APP}/shared_prefs/{APP}_preferences.xml'
KEY = 'accessibility_services_to_keep_running'
KEEP = re.compile(rb'[ \t]*<set name="' + KEY.encode() + rb'"\s*(?:/>|>.*?</set>)\r?\n?', re.S)


def normalize(component):
    """Expand `pkg/.Cls` to `pkg/pkg.Cls`, the form Android logs and compares."""
    pkg, _, cls = component.strip().partition('/')
    if not pkg or not cls:
        raise SystemExit(f'Not a component: {component!r}')
    return f'{pkg}/{pkg}{cls}' if cls.startswith('.') else f'{pkg}/{cls}'


def parse_setting(value):
    value = value.strip()
    if value in ('', 'null'):
        return set()
    return {normalize(c) for c in value.split(':') if c}


def without_keep(prefs):
    """Drop MacroDroid's keep-running list, leaving every other pref byte for byte."""
    return KEEP.sub(b'', prefs)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--services', type=Path, required=True)
    parser.add_argument('action', choices=['plan', 'check', 'apply'])
    args = parser.parse_args()
    services = sorted({normalize(s) for s in json.loads(args.services.read_text())})

    def root(script, data=b''):
        return subprocess.run(['adb', '-s', args.serial, 'shell', '-T', 'su -c ' + shlex.quote('set -e\n' + script)],
                              input=data, check=True, stdout=subprocess.PIPE).stdout

    root('''[ "$(getprop ro.product.device)" = OP612DL1 ]
        [ "$(getprop ro.product.model)" = CPH2767 ]''')
    installed = set(root('pm list packages | cut -d: -f2').decode().split())
    missing = sorted({s.split('/')[0] for s in services} - installed)
    if missing:
        raise SystemExit('Not installed: ' + ', '.join(missing))

    def state():
        prefs = root(f'if test -f {PREFS}; then cat {PREFS}; fi') if APP in installed else b''
        setting = parse_setting(root('settings get secure enabled_accessibility_services').decode())
        enabled = root('settings get secure accessibility_enabled').decode().strip() == '1'
        return prefs, setting, enabled

    prefs, setting, enabled = state()
    drift = []
    if without_keep(prefs) != prefs:
        drift.append(f'MacroDroid {KEY}: remove')
    if setting != set(services) or not enabled:
        drift.append(f'enabled_accessibility_services: {sorted(setting)} -> {services}')
    if not drift:
        print('Accessibility services match')
        return
    if args.action != 'apply':
        print('\n'.join(drift))
        raise SystemExit(int(args.action == 'check'))

    after = without_keep(prefs)
    if after != prefs:
        # A force-stop alone is not enough: Android rebinds MacroDroid's accessibility
        # service at once and the new process flushes its old prefs over ours.
        root(f'''pm disable-user --user 0 {APP} >/dev/null
            trap 'pm enable --user 0 {APP} >/dev/null' EXIT
            am force-stop --user 0 {APP}
            sleep 2
            ! pidof {APP} >/dev/null
            sha256sum {PREFS} | grep ^{hashlib.sha256(prefs).hexdigest()} >/dev/null
            cat > {PREFS}
        ''', after)
    value = shlex.quote(':'.join(services))
    root(f'settings put secure enabled_accessibility_services {value}\n'
         'settings put secure accessibility_enabled 1\n'
         'sleep 10')
    prefs, setting, enabled = state()
    if without_keep(prefs) != prefs or setting != set(services) or not enabled:
        raise SystemExit(f'Reverted within 10s: {sorted(setting)}')
    print('Accessibility services applied')


if __name__ == '__main__':
    main()
