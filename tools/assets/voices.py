"""Race engineer lines through ElevenLabs. Skipped when no key is configured."""
import json
import os
import pathlib
import re
import sys
import urllib.error
import urllib.request

key = os.environ.get('ELEVENLABS_API_KEY')
if not key:
    print('ELEVENLABS_API_KEY is not set: building with subtitles only')
    sys.exit(0)

root = pathlib.Path(__file__).resolve().parents[2]
source = (root / 'game/scripts/sound.gd').read_text(encoding='utf-8')
block = source.split('const RADIO := {')[1].split('}')[0]
lines = re.findall(r'"(\w+)":\s*"([^"]+)"', block)
out = root / 'game/assets/voice'
out.mkdir(parents=True, exist_ok=True)


def call(url, body=None):
    request = urllib.request.Request(url, data=body, headers={'xi-api-key': key, 'Content-Type': 'application/json'})
    with urllib.request.urlopen(request, timeout=120) as response:
        return response.read()


try:
    voice = os.environ.get('ELEVENLABS_VOICE_ID')
    if not voice:
        voices = json.loads(call('https://api.elevenlabs.io/v1/voices'))['voices']
        male = [v for v in voices if (v.get('labels') or {}).get('gender') == 'male']
        voice = (male or voices)[0]['voice_id']
    for name, text in lines:
        body = json.dumps({'text': text, 'model_id': 'eleven_multilingual_v2'}).encode()
        audio = call('https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128' % voice, body)
        (out / (name + '.mp3')).write_bytes(audio)
        print('voice', name, len(audio))
except urllib.error.HTTPError as error:
    # The game still builds, with subtitles, if the account refuses the request.
    print('::warning::ElevenLabs failed: %s %s' % (error.code, error.read()[:300]))
