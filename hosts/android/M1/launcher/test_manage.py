import unittest

from manage import dump, merge, read_store, write_store

XML = b"""<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <int name="look.depth" value="18" />
    <long name="stamp" value="99" />
    <boolean name="fullscreen" value="false" />
    <string name="tint">a &amp; &quot;b&quot;</string>
    <set name="tags"><string>y</string><string>x</string></set>
    <string name="app_launcher_az_usage_stats_v1">{}</string>
</map>
"""


class Manage(unittest.TestCase):
    def test_roundtrip(self):
        values = read_store(XML)
        self.assertEqual(read_store(write_store(values)), values)
        self.assertEqual(values['tags'], ('set', ['x', 'y']))

    def test_merge_keeps_types_and_untouched_keys(self):
        new, drift = merge(read_store(XML), {'look.depth': 20, 'stamp': 5, 'fullscreen': False})
        self.assertEqual(new['look.depth'], ('int', 20))
        self.assertEqual(new['stamp'], ('long', 5))
        self.assertEqual(len(drift), 2)
        self.assertIn('app_launcher_az_usage_stats_v1', new)

    def test_merge_noop_and_remove(self):
        self.assertEqual(merge(read_store(XML), {'tint': 'a & "b"', 'tags': ['y', 'x']})[1], [])
        new, drift = merge(read_store(XML), {'tint': None, 'missing': None})
        self.assertNotIn('tint', new)
        self.assertEqual(len(drift), 1)

    def test_dump_skips_volatile(self):
        out = dump({'main': read_store(XML)})
        self.assertIn('"look.depth" = 18;', out)
        self.assertIn('stamp = { type = "long"; value = 99; };', out)
        self.assertNotIn('usage_stats', out)

    def test_empty_store(self):
        self.assertEqual(read_store(write_store({})), {})


if __name__ == '__main__':
    unittest.main()
