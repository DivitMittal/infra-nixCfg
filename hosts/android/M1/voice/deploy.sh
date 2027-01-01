# shellcheck shell=bash
set -euo pipefail
umask 077
: "${VOICE_APK:?run through nix run .#m1-voice}"
[[ $# == 2 && $1 == --serial && -n $2 ]] || { echo 'usage: m1-voice --serial SERIAL' >&2; exit 2; }
serial=$2
phone() { adb -s "$serial" "$@"; }
[[ $(phone shell getprop ro.product.device) == OP612DL1 && $(phone shell getprop ro.product.model) == CPH2767 ]]
[[ $(phone shell am get-current-user) == 0 ]]
[[ $(phone shell settings get secure default_input_method) == juloo.keyboard2/.Keyboard2 ]]
# Stable local signing identity. No keys or signed APKs enter the Nix store.
state=${XDG_DATA_HOME:-$HOME/.local/share}/m1-voice
mkdir -p "$state"
chmod 700 "$state"
if [[ ! -e $state/signing.p12 ]]; then
  [[ ! -e $state/password ]] || { echo 'Restore missing signing key first' >&2; exit 1; }
  openssl rand -hex 32 > "$state/password"
  keytool -genkeypair -keystore "$state/signing.p12" -storetype PKCS12 -storepass:file "$state/password" \
    -alias voice -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=M1 Local Voice'
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
java -jar "$VOICE_APK/apksigner.jar" sign --ks "$state/signing.p12" --ks-pass "file:$state/password" \
  --out "$work/voice.apk" "$VOICE_APK/unsigned.apk"
java -jar "$VOICE_APK/apksigner.jar" verify "$work/voice.apk"
phone install --no-incremental -r "$work/voice.apk"
phone shell 'su -c "pm grant dev.divit.localvoice android.permission.RECORD_AUDIO"'
# Read and provision only on M1. No credentials in argv, adb output, or shared storage.
phone shell -T 'su -c "sh -s"' <<'DEVICE'
set -eu
umask 077
home=/data/user/0/com.termux.launcher.nix/files
ctl=$home/home/.launcherctl
base=$(head -1 "$ctl/endpoint")
port=${base#http://127.0.0.1:}
case "$port" in ''|*[!0-9]*) exit 1;; esac
[ "$port" -gt 0 ] && [ "$port" -lt 65536 ] || exit 1
[ -s "$ctl/token" ]
api() {
  { printf 'Authorization: Bearer '; cat "$ctl/token"; printf '\n'; } |
    curl --noproxy '*' --connect-timeout 3 --max-time 30 -fsS -H @- "$@"
}
model=$home/tai/models/whisper-acft-base
api "$base/v1/ai/models/downloads" >/dev/null
if [ ! -s "$model/acft_whisper_base_10s_drq.tflite" ] || [ ! -s "$model/tokenizer.json" ]; then
  api -H 'Content-Type: application/json' -d '{"modelId":"whisper-acft-base"}' "$base/v1/ai/models/download-catalog" >/dev/null
  echo 'Whisper download requested. Rerun after installation.' >&2
  exit 3
fi
app=/data/user/0/dev.divit.localvoice
uid=$(stat -c %u "$app")
[ "$uid" -ge 10000 ]
mkdir -p "$app/files"
chown "$uid:$uid" "$app/files"
tmp=$(mktemp "$app/files/endpoint.XXXXXX")
{ echo "$port"; cat "$ctl/token"; } >"$tmp"
chmod 600 "$tmp"
chown "$uid:$uid" "$tmp"
mv -f "$tmp" "$app/files/endpoint"
label=$(stat -c %C "$app")
case "$label" in u:object_r:app_data_file:s0:c*) ;; *) exit 1;; esac
chcon "$label" "$app/files" "$app/files/endpoint"
DEVICE
ime=dev.divit.localvoice/.VoiceIme
phone shell 'su -c "ime enable dev.divit.localvoice/.VoiceIme"'
phone shell ime list -s | grep -Fx "$ime"
# Unexpected Keyboard 2.2.1 stores a comma-terminated list of voice IMEs.
# Keep Google's fallback enabled. If the list changes UK shows its own picker.
phone shell -T 'su -c "sh -s"' <<'DEVICE'
set -eu
localime=dev.divit.localvoice/.VoiceIme
google=com.google.android.tts/com.google.android.apps.speech.tts.googletts.settings.asr.voiceime.VoiceInputMethodService
known=$(ime list -s | while read -r id; do
  case "$id" in "$google"|"$localime") printf '%s,' "$id";; esac
done)
case "$known" in *"$localime,"*) ;; *) exit 1;; esac
prefs=shared_prefs/juloo.keyboard2_preferences.xml
for root in /data/user/0 /data/user_de/0; do
  file=$root/juloo.keyboard2/$prefs
  grep -q '</map>' "$file"
  if grep -Fq "name=\"voice_ime_last_used\">$localime</string>" "$file" &&
     grep -Fq "name=\"voice_ime_known\">$known</string>" "$file"; then continue; fi
  am force-stop juloo.keyboard2
  tmp=$(mktemp "$file.XXXXXX")
  sed '/name="voice_ime_last_used"/d; /name="voice_ime_known"/d; /<\/map>/d' "$file" >"$tmp"
  printf '    <string name="voice_ime_last_used">%s</string>\n    <string name="voice_ime_known">%s</string>\n</map>\n' "$localime" "$known" >>"$tmp"
  chown "$(stat -c %u:%g "$file")" "$tmp"
  chmod "$(stat -c %a "$file")" "$tmp"
  chcon "$(stat -c %C "$file")" "$tmp"
  mv -f "$tmp" "$file"
done
ime set juloo.keyboard2/.Keyboard2
DEVICE
