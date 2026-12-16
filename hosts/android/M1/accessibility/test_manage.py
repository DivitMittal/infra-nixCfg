import unittest

from manage import granted, normalize, parse_setting

A = 'com.arlosoft.macrodroid/com.arlosoft.macrodroid.X'
B = 'com.wispr.flowapp/com.wispr.flowapp.service.FlowAccessibilityService'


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

    def test_granted(self):
        self.assertTrue(granted('      android.permission.WRITE_SECURE_SETTINGS: granted=true\n'))
        self.assertFalse(granted('      android.permission.WRITE_SECURE_SETTINGS: granted=false\n'))
        self.assertFalse(granted(''))


if __name__ == '__main__':
    unittest.main()
