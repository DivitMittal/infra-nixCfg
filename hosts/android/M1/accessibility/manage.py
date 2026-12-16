"""Keep M1's declared accessibility services on.

MacroDroid's "keep accessibility services running" rewrites
secure/enabled_accessibility_services to its own list whenever it changes, which
switches off every other service about a second later. Writing the declared list after
revoking MacroDroid's WRITE_SECURE_SETTINGS resets that loop. MacroDroid re-grants it
through root, which is fine once its loop has the new list.
"""

import argparse
import json
from pathlib import Path
import shlex
import subprocess

GUARD = 'com.arlosoft.macrodroid'
PERMISSION = 'android.permission.WRITE_SECURE_SETTINGS'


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


def granted(dumpsys):
    return f'{PERMISSION}: granted=true' in dumpsys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--services', type=Path, required=True)
    parser.add_argument('action', choices=['plan', 'check', 'apply'])
    args = parser.parse_args()
    services = sorted({normalize(s) for s in json.loads(args.services.read_text())})

    def root(script):
        return subprocess.run(['adb', '-s', args.serial, 'shell', '-T', 'su -c ' + shlex.quote('set -e\n' + script)],
                              check=True, stdout=subprocess.PIPE).stdout.decode()

    root('''[ "$(getprop ro.product.device)" = OP612DL1 ]
        [ "$(getprop ro.product.model)" = CPH2767 ]''')
    installed = set(root('pm list packages | cut -d: -f2').split())
    missing = sorted({s.split('/')[0] for s in services} - installed)
    if missing:
        raise SystemExit('Not installed: ' + ', '.join(missing))

    def state():
        guard = GUARD in installed and granted(root(f'dumpsys package {GUARD}'))
        setting = parse_setting(root('settings get secure enabled_accessibility_services'))
        enabled = root('settings get secure accessibility_enabled').strip() == '1'
        return guard, setting, enabled

    guard, setting, enabled = state()
    drift = []
    if setting != set(services) or not enabled:
        drift.append(f'enabled_accessibility_services: {sorted(setting)} -> {services}')
    if not drift:
        print('Accessibility services match')
        return
    if args.action != 'apply':
        print('\n'.join(drift))
        raise SystemExit(int(args.action == 'check'))

    # MacroDroid re-grants itself through its root grant, so this only knocks the running
    # keep-alive loop off the old list. The readback below is what has to hold.
    if guard:
        root(f'pm revoke {GUARD} {PERMISSION}')
    value = shlex.quote(':'.join(services))
    root(f'settings put secure enabled_accessibility_services {value}\n'
         'settings put secure accessibility_enabled 1\n'
         'sleep 10')
    _, setting, enabled = state()
    if setting != set(services) or not enabled:
        raise SystemExit(f'Reverted within 10s: {sorted(setting)}')
    print('Accessibility services applied')


if __name__ == '__main__':
    main()
