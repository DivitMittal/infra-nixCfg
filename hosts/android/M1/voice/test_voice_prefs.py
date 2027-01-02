import unittest
import xml.etree.ElementTree as ET

from voice_prefs import LOCAL, update


class VoicePreferences(unittest.TestCase):
    def test_compact_preferences_survive_voice_setup(self):
        # The layout writer puts style elements on the same line as </map>.
        original = (b'<map><string name="layouts">a &amp; b</string>\n'
                    b'<string name="voice_ime_last_used">old</string>'
                    b'<string name="theme">altblack</string>'
                    b'<float name="character_size" value="1.3"/></map>')
        known = LOCAL + ','
        result = update(original, known)
        root = ET.fromstring(result)
        self.assertEqual(root.findtext("*[@name='layouts']"), 'a & b')
        self.assertEqual(root.findtext("*[@name='theme']"), 'altblack')
        self.assertEqual(root.find("float[@name='character_size']").get('value'), '1.3')
        self.assertEqual(root.findtext("*[@name='voice_ime_last_used']"), LOCAL)
        self.assertEqual(root.findtext("*[@name='voice_ime_known']"), known)
        self.assertEqual(update(result, known), result)
