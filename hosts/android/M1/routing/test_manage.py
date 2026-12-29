import unittest

from manage import reconcile


class ManagedScenario(unittest.TestCase):
    plan = {'id': 'm1-china-wifi', 'trigger': {'kind': 'manual'}}

    def test_seed_and_reapply(self):
        value = reconcile(b'', self.plan)
        self.assertEqual(reconcile(value, self.plan), value)

    def test_update_owned_plan(self):
        value = reconcile(b'', dict(self.plan, name='previous'))
        self.assertEqual(reconcile(value, self.plan), reconcile(b'', self.plan))

    def test_refuse_unmanaged_state(self):
        for value in (reconcile(b'', {'id': 'personal'}),
                      b'<map><string name="manual_id">mine</string></map>'):
            self.assertRaises(SystemExit, reconcile, value, self.plan)
