"""Prepare a scenarios-only MultiRoute import from a fresh M1 export."""

import argparse
import json
import re
from pathlib import Path

PACKAGES = ('tv.danmaku.bili', 'com.sina.weibo', 'com.tencent.mm')


def prepare(export, interface):
    if export.get('format') != 'multiroute-config' or export.get('version') != 3:
        raise ValueError('Expected MultiRoute v3 export')
    if not re.fullmatch(r'wlan[0-9]{1,11}', interface):
        raise ValueError('Supply the verified Wi-Fi interface name')
    # Import replaces this entire category, including pause and mode state.
    scenarios = export['scenarios']
    if scenarios.get('profiles') != [] or scenarios.get('manualIds') != []:
        raise ValueError('Existing plans: do not replace scenarios')
    if scenarios.get('routingPaused', False) is not False:
        raise ValueError('Routing is paused')
    if scenarios.get('mode') not in ('auto', 'manual', 'disabled'):
        raise ValueError('Unknown scenario mode')
    assignments = export['assignments']
    if not isinstance(assignments, dict) or any(
        key.split('@')[0] in PACKAGES for key in assignments
    ):
        raise ValueError('Target already has a base rule')
    plan = {
        'id': 'm1-china-wifi',
        'name': 'M1 China apps (Wi-Fi)',
        'enabled': True,
        'priority': 0,
        'trigger': {'kind': 'manual'},
        'overrides': dict.fromkeys(PACKAGES, interface),
    }
    return {
        'format': 'multiroute-config',
        'version': 3,
        'scenarios': {'mode': scenarios['mode'], 'manualIds': [], 'profiles': [plan]},
    }


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('export', type=Path)
    parser.add_argument('interface')
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    try:
        result = prepare(json.loads(args.export.read_text()), args.interface)
        with args.output.open('x') as output:
            print(json.dumps(result, indent=2), file=output)
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        parser.error(str(error))
