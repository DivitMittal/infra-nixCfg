"""Device-free checks for the managed-configuration writer."""

import unittest

import restrictions


class RestrictionTests(unittest.TestCase):
    values = {"BrowserSignin": 0, "MetricsReportingEnabled": False,
              "URLBlocklist": ["example.com"], "ExtensionSettings": {"*": {"installation_mode": "allowed"}}}

    def test_round_trip(self):
        wanted = restrictions.desired(self.values)
        self.assertEqual(restrictions.parse(restrictions.render(wanted).decode()), wanted)

    def test_types(self):
        wanted = restrictions.desired(self.values)
        self.assertEqual(wanted["BrowserSignin"], ("i", "0"))
        self.assertEqual(wanted["MetricsReportingEnabled"], ("b", "false"))
        self.assertEqual(wanted["URLBlocklist"], ("s", '["example.com"]'))

    def test_diff_reports_removed_keys(self):
        current = restrictions.desired({"Old": True, "Keep": 1})
        self.assertEqual(restrictions.diff(current, restrictions.desired({"Keep": 1})), ["Old"])

    def test_android_written_file(self):
        xml = ('<?xml version="1.0"?><restrictions><entry key="A" type="b">true</entry>'
               '<entry key="L" m="2"><value>x</value><value>y</value></entry></restrictions>')
        self.assertEqual(restrictions.parse(xml), {"A": ("b", "true"), "L": ("sa", '["x","y"]')})

    def test_rejects_float(self):
        with self.assertRaises(ValueError):
            restrictions.desired({"x": 1.5})


if __name__ == "__main__":
    unittest.main()
