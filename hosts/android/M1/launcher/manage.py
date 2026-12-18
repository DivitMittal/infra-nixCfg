"""Declarative Termux Launcher (com.termux.launcher.nix) settings over root ADB.

The launcher keeps its UI settings in Android SharedPreferences, and its only restore path is the
in-app Import settings file picker. This merges a declared subset of keys into those XML stores
as root, the same way the other M1 managers handle app prefs. Keys not declared are left alone.

    plan   show what apply would change
    check  like plan, exit 1 on drift
    apply  stop the launcher, write the stores, start it again
    dump   print the phone's current settings as a Nix attrset (to seed settings.nix)
"""
import argparse
import hashlib
import json
import re
import shlex
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

APP = 'com.termux.launcher.nix'
PREFS_DIR = f'/data/user/0/{APP}/shared_prefs'
MAIN_STORE = f'{APP}_preferences'
HOME = f'{APP}/com.termux.app.TermuxActivity'

# Stores `dump` reads; `main` is an alias for the edition-named main store.
DUMP_STORES = ['main', 'dock_layouts', 'layouts', 'termux_fonts', 'termux_privileged_policy']

# Keys that are state, history, caches, secrets or one-shot migrations, never settings.
# Mirrors SettingsBackupFormat's denylist, plus migration and onboarding flags.
VOLATILE = re.compile(
    r'(_usage_stats|_stats_v1|_query_memory|_sort_state|_answered_other|back_stack_state'
    r'|return_state|current_session|last_notification_id|last_pending_intent|_shown$'
    r'|keyboard_turned_off|managed_wallpaper_|extra_keys_default_offered|x11_defaults_applied'
    r'|^wallpaper_enabled_|^first_run_|^first_boot_tour_|_number_since_boot$|_prompted$'
    r'|_migrat|_done$|_adopted|_version$|^setup_|_tips_done|_healed$|_nudge$|_seen$|_reset_card'
    r'|_pinned_once$|_dropped_|_snapshot$|_token$|^tai_gpu_probe|_cleaned_|_retired_|wall_last_page'
    r'|_written$|keyboard_open|_forgotten$|^glass_reset|_sentinel|^terl_upgrade|weather_location)')


def store_file(name):
    return f'{PREFS_DIR}/{MAIN_STORE if name == "main" else name}.xml'


# ------------------------------------------------------------------ typed values

def infer(value):
    """A declared value as (type, value); `{type, value}` pins the type explicitly."""
    if isinstance(value, dict):
        if set(value) != {'type', 'value'}:
            raise SystemExit(f'Typed value needs exactly type and value: {value!r}')
        return value['type'], value['value']
    if isinstance(value, bool):
        return 'boolean', value
    if isinstance(value, int):
        return 'int', value
    if isinstance(value, float):
        return 'float', value
    if isinstance(value, str):
        return 'string', value
    if isinstance(value, list):
        return 'set', sorted(value)
    if value is None:
        return 'remove', None
    raise SystemExit(f'Unsupported value: {value!r}')


def read_store(xml):
    """{key: (type, value)} from a SharedPreferences XML file's bytes."""
    if not xml.strip():
        return {}
    out = {}
    for el in ET.fromstring(xml):
        name, tag = el.get('name'), el.tag
        if tag == 'boolean':
            out[name] = (tag, el.get('value') == 'true')
        elif tag in ('int', 'long'):
            out[name] = (tag, int(el.get('value')))
        elif tag == 'float':
            out[name] = (tag, float(el.get('value')))
        elif tag == 'string':
            out[name] = (tag, el.text or '')
        elif tag == 'set':
            out[name] = (tag, sorted(s.text or '' for s in el))
        else:
            out[name] = (tag, el.get('value'))
    return out


def fmt_float(v):
    return repr(float(v))


def write_store(values):
    """SharedPreferences XML for {key: (type, value)}, in Android's own layout."""
    lines = ["<?xml version='1.0' encoding='utf-8' standalone='yes' ?>"]
    if not values:
        return ('\n'.join(lines + ['<map />']) + '\n').encode()
    lines.append('<map>')
    esc = lambda s: (s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
                     .replace('"', '&quot;'))
    for key in sorted(values):
        tag, value = values[key]
        name = esc(key)
        if tag == 'boolean':
            lines.append(f'    <boolean name="{name}" value="{str(value).lower()}" />')
        elif tag in ('int', 'long'):
            lines.append(f'    <{tag} name="{name}" value="{int(value)}" />')
        elif tag == 'float':
            lines.append(f'    <float name="{name}" value="{fmt_float(value)}" />')
        elif tag == 'string':
            lines.append(f'    <string name="{name}">{esc(value)}</string>')
        elif tag == 'set':
            if value:
                lines.append(f'    <set name="{name}">')
                lines += [f'        <string>{esc(s)}</string>' for s in value]
                lines.append('    </set>')
            else:
                lines.append(f'    <set name="{name}" />')
        else:
            raise SystemExit(f'Cannot write {tag} {key}')
    lines.append('</map>')
    return ('\n'.join(lines) + '\n').encode()


def merge(current, declared):
    """(new store values, drift lines). The phone's type wins over the inferred one for
    int/long/float, so `look.depth = 18` stays an int and a long stays a long."""
    new = dict(current)
    drift = []
    for key, raw in declared.items():
        tag, value = infer(raw)
        have = current.get(key)
        if tag == 'remove':
            if have is not None:
                del new[key]
                drift.append(f'{key}: {have[1]!r} -> (removed)')
            continue
        if have and isinstance(raw, (int, float)) and not isinstance(raw, bool) \
                and have[0] in ('int', 'long', 'float'):
            tag = have[0]
            value = float(value) if tag == 'float' else int(value)
        if have != (tag, value):
            new[key] = (tag, value)
            drift.append(f'{key}: {have[1] if have else "(unset)"!r} -> {value!r}')
    return new, drift


# ------------------------------------------------------------------ nix output

def nix_str(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"').replace('${', '\\${') + '"'


def nix_value(tag, value):
    if tag == 'boolean':
        return 'true' if value else 'false'
    if tag == 'int':
        return str(value)
    if tag == 'long':
        return f'{{ type = "long"; value = {value}; }}'
    if tag == 'float':
        return fmt_float(value)
    if tag == 'set':
        return '[' + ' '.join(nix_str(s) for s in value) + ']'
    return nix_str(value)


def nix_key(key):
    return key if re.fullmatch(r'[A-Za-z_][A-Za-z0-9_\'-]*', key) else nix_str(key)


def dump(stores):
    out = ['{']
    for name, values in stores.items():
        keep = {k: v for k, v in values.items() if not VOLATILE.search(k)}
        if not keep:
            continue
        out.append(f'  {nix_key(name)} = {{')
        out += [f'    {nix_key(k)} = {nix_value(*keep[k])};' for k in sorted(keep)]
        out.append('  };')
    out.append('}')
    return '\n'.join(out)


# ------------------------------------------------------------------ device

def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--settings', type=Path, help='JSON {store: {key: value}}')
    parser.add_argument('action', choices=['plan', 'check', 'apply', 'dump'])
    args = parser.parse_args()

    def root(script, data=b''):
        return subprocess.run(['adb', '-s', args.serial, 'shell', '-T', 'su -c ' + shlex.quote('set -e\n' + script)],
                              input=data, check=True, stdout=subprocess.PIPE).stdout

    root(f'pm path {APP} >/dev/null')

    def read(name):
        f = store_file(name)
        return root(f'if test -f {f}; then cat {f}; fi')

    if args.action == 'dump':
        print(dump({name: read_store(read(name)) for name in DUMP_STORES}))
        return

    if not args.settings:
        parser.error('--settings is required for plan/check/apply')
    declared = json.loads(args.settings.read_text())
    changes = {}
    for name, keys in declared.items():
        raw = read(name)
        new, drift = merge(read_store(raw), keys)
        if drift:
            changes[name] = (raw, new, drift)

    if not changes:
        print('Launcher settings match')
        return
    for name, (_, _, drift) in changes.items():
        print(f'[{name}]')
        print('\n'.join('  ' + d for d in drift))
    if args.action != 'apply':
        raise SystemExit(int(args.action == 'check'))

    # The launcher is the HOME app, so Android restarts it the moment it is killed and the new
    # process could flush its old values over ours; keep it disabled while the stores change.
    # Disabling the app drops its HOME role, so the trap also hands the role back.
    script = [f'pm disable-user --user 0 {APP} >/dev/null',
              f"trap 'pm enable --user 0 {APP} >/dev/null; "
              f"cmd role add-role-holder --user 0 android.app.role.HOME {APP} 0 >/dev/null 2>&1 || true; "
              f"am start -n {HOME} >/dev/null 2>&1 || true' EXIT",
              f'am force-stop --user 0 {APP}', 'sleep 2', f'! pidof {APP} >/dev/null']
    blobs = b''
    for name, (raw, new, _) in changes.items():
        f, data = store_file(name), write_store(new)
        if raw:
            script.append(f'sha256sum {f} | grep -q ^{hashlib.sha256(raw).hexdigest()}')
        else:
            # A brand new store takes the owner of the directory, as the app would create it.
            script.append(f'touch {f}; chown $(stat -c %u:%g {PREFS_DIR}) {f}; chmod 660 {f}')
        script.append(f'head -c {len(data)} > {f}')
        blobs += data
    root('\n'.join(script), blobs)

    for name, keys in declared.items():
        if merge(read_store(read(name)), keys)[1]:
            raise SystemExit(f'{name}: not applied')
    print('Launcher settings applied (open terminal sessions were closed)')


if __name__ == '__main__':
    sys.exit(main())
