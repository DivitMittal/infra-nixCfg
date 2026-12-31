import unittest

from china import prepare


class ChinaPlan(unittest.TestCase):
    def setUp(self):
        self.export = {
            'format': 'multiroute-config', 'version': 3,
            'scenarios': {'mode': 'auto', 'profiles': [], 'manualIds': []},
            'assignments': {'unrelated.app': 'wlan0'},
            'settings': {'dnsFollowsChannel': False},
        }

    def test_manual_only(self):
        for mode in ('manual', 'auto', 'disabled'):
            self.export['scenarios']['mode'] = mode
            result = prepare(self.export, 'wlan1')
            self.assertEqual(set(result), {'format', 'version', 'scenarios'})
            scenarios = result['scenarios']
            self.assertEqual(scenarios['mode'], mode)
            self.assertEqual(scenarios['manualIds'], [])
            plan, = scenarios['profiles']
            self.assertEqual(plan['trigger'], {'kind': 'manual'})
            self.assertFalse(plan.get('bypassBaseRules'))
            self.assertEqual(plan['overrides'], {
                'tv.danmaku.bili': 'wlan1', 'com.sina.weibo': 'wlan1',
                'com.tencent.mm': 'wlan1',
            })

    def test_conflicts(self):
        for changes in ({'profiles': [{}]}, {'manualIds': ['old']}, {'routingPaused': True}):
            export = dict(self.export, scenarios={**self.export['scenarios'], **changes})
            self.assertRaises(ValueError, prepare, export, 'wlan0')
        self.assertRaises(ValueError, prepare, dict(self.export, version=2), 'wlan0')
        self.export['assignments']['com.tencent.mm'] = 'wlan1'
        self.assertRaises(ValueError, prepare, self.export, 'wlan0')

    def test_no_implicit_destination(self):
        for interface in ('', 'default', 'tun0', 'wlan1;foo', 'https://example.org'):
            self.assertRaises(ValueError, prepare, self.export, interface)
