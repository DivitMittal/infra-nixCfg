import json
import unittest

from rikkahub import fields, message, update


def providers(items):
    return message(1, message(1, b"providers") + message(2, message(5, json.dumps(items).encode())))


class RikkaHubTest(unittest.TestCase):
    def test_add_preserves_other_entries_and_is_idempotent(self):
        other = message(1, message(1, b"other") + message(2, b"\x08\x01"))
        data = other + providers([{"name": "Existing", "type": "openai"}])
        result = update(data, "http://100.91.1.103:8317/v1", "fake", ["test-model"])
        self.assertTrue(result.startswith(other))
        entry = list(fields(list(fields(result))[1][1]))
        items = json.loads(list(fields(entry[1][1]))[0][1])
        self.assertEqual(items[0]["name"], "Existing")
        self.assertEqual(items[1]["models"][0]["modelId"], "test-model")
        self.assertEqual(update(result, "http://100.91.1.103:8317/v1", "fake"), result)

    def test_refuses_conflicting_provider_type(self):
        with self.assertRaises(ValueError):
            update(providers([{"name": "CLIProxyAPI (T3)", "type": "google"}]), "url", "fake")
