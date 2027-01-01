"""Select local dictation without rewriting unrelated Unexpected Keyboard settings."""

import shlex
import subprocess
import sys
import xml.etree.ElementTree as ET

LOCAL = 'dev.divit.localvoice/.VoiceIme'
GOOGLE = 'com.google.android.tts/com.google.android.apps.speech.tts.googletts.settings.asr.voiceime.VoiceInputMethodService'
STORES = [f'/data/{store}/0/juloo.keyboard2/shared_prefs/juloo.keyboard2_preferences.xml'
          for store in ('user', 'user_de')]


def update(data, known):
    root = ET.fromstring(data)
    if root.tag != 'map':
        raise ValueError('Unexpected preferences format')
    changed = False
    for name, value in [('voice_ime_last_used', LOCAL), ('voice_ime_known', known)]:
        entries = root.findall(f"./*[@name='{name}']")
        if len(entries) == 1 and entries[0].tag == 'string' and entries[0].text == value:
            continue
        for entry in entries:
            root.remove(entry)
        ET.SubElement(root, 'string', name=name).text = value
        changed = True
    return ET.tostring(root, encoding='utf-8', xml_declaration=True) if changed else data


def main(serial):
    def run(command, data=None):
        return subprocess.check_output(['adb', '-s', serial, 'shell', '-T',
                                        'su -c ' + shlex.quote(command)], input=data)

    enabled = run('ime list -s').decode().splitlines()
    if LOCAL not in enabled:
        raise RuntimeError('Local Voice is not enabled')
    # 2.2.1 remembers voice providers as a comma-terminated list, in Android order.
    known = ''.join(ime + ',' for ime in enabled if ime in (GOOGLE, LOCAL))
    current = {path: run('cat ' + path) for path in STORES}
    if all(update(xml, known) == xml for xml in current.values()):
        return
    run('am force-stop juloo.keyboard2')
    try:
        for path in STORES:
            original = run('cat ' + path)
            desired = update(original, known)
            if desired == original:
                continue
            run(f'''set -eu
                file={path}
                tmp=$(mktemp "$file.XXXXXX")
                trap 'rm -f "$tmp"' EXIT
                cat >"$tmp"
                chown "$(stat -c %u:%g "$file")" "$tmp"
                chmod "$(stat -c %a "$file")" "$tmp"
                chcon "$(stat -c %C "$file")" "$tmp"
                mv -f "$tmp" "$file"''', desired)
            if run('cat ' + path) != desired:
                raise RuntimeError(f'Failed to verify {path}')
    finally:
        run('ime set juloo.keyboard2/.Keyboard2')


if __name__ == '__main__':
    main(sys.argv[1])
