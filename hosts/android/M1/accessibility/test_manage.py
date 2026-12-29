import unittest

from manage import normalize, parse_setting, without_keep

A = 'com.arlosoft.macrodroid/com.arlosoft.macrodroid.X'
B = 'com.wispr.flowapp/com.wispr.flowapp.service.FlowAccessibilityService'
HEAD = b"<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n"
TAIL = b'    <string name="preferences:dark_mode">-1</string>\n</map>\n'
KEEP = b'''    <set name="accessibility_services_to_keep_running">
        <string>com.arlosoft.macrodroid/.X</string>
    </set>
'''


class Accessibility(unittest.TestCase):
    def test_normalize(self):
        self.assertEqual(normalize('com.arlosoft.macrodroid/.X'), A)
        self.assertEqual(normalize(A), A)
        for bad in ('nope', '/x', 'pkg/'):
            self.assertRaises(SystemExit, normalize, bad)

    def test_parse_setting(self):
        self.assertEqual(parse_setting('null\n'), set())
        self.assertEqual(parse_setting(''), set())
        self.assertEqual(parse_setting(f'com.arlosoft.macrodroid/.X:{B}\n'), {A, B})

    def test_without_keep(self):
        self.assertEqual(without_keep(HEAD + KEEP + TAIL), HEAD + TAIL)
        self.assertEqual(without_keep(HEAD + TAIL), HEAD + TAIL)
        empty = b'    <set name="accessibility_services_to_keep_running" />\n'
        self.assertEqual(without_keep(HEAD + empty + TAIL), HEAD + TAIL)
        self.assertEqual(without_keep(b''), b'')


if __name__ == '__main__':
    unittest.main()
