import json
import unittest
from unittest.mock import Mock, patch

import titanium

ID = "mnjggcdmjocbbbhaepdhchncahnbgone"
TARGET = f"{titanium.DIRECTORY}/{ID}.json"


class TitaniumTest(unittest.TestCase):
    def test_manifest(self):
        titanium.check_manifest([ID])
        for bad in ({}, ["../../bad"], [ID, ID], [None]):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                titanium.check_manifest(bad)

    @patch("titanium.prefs.exists", return_value=False)
    @patch("titanium.prefs.push")
    def test_plan_never_writes(self, push, exists):
        device = Mock()
        self.assertEqual(titanium.reconcile(device, [ID], False), 3)
        push.assert_not_called()
        device.shell.assert_not_called()

    @patch("titanium.prefs.exists", return_value=True)
    @patch("titanium.deploy.root_shell", return_value="{}")
    def test_conflict(self, root, exists):
        with self.assertRaisesRegex(RuntimeError, "refusing to overwrite"):
            titanium.changes(Mock(), [ID])

    @patch("titanium.prefs.exists", return_value=True)
    @patch("titanium.deploy.root_shell")
    def test_verify_rejects_disabled(self, root, exists):
        for reasons, expected in (([], 0), ([1], 3)):
            root.return_value = json.dumps({"extensions": {"settings": {ID: {"disable_reasons": reasons}}}})
            self.assertEqual(titanium.verify(Mock(), [ID]), expected)

    @patch("titanium.changes", side_effect=[[(ID, TARGET)], []])
    @patch("titanium.prefs.exists", return_value=True)
    @patch("titanium.prefs.app_uid", return_value="10491")
    @patch("titanium.prefs.push")
    def test_apply_writes_only_loader_file(self, push, uid, exists, changes):
        device = Mock()
        self.assertEqual(titanium.reconcile(device, [ID], True), 0)
        device.shell.assert_called_once_with("am", "force-stop", titanium.PACKAGE)
        self.assertEqual(push.call_args.args[:2], (device, TARGET))
        self.assertEqual(json.loads(push.call_args.args[2]), {"external_update_url": titanium.UPDATE_URL})
