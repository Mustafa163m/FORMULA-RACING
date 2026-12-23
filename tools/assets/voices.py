"""Spoken lines and ambience through ElevenLabs. Skipped when no key is configured.

Every clip is cached under .voice-cache by what was asked for, so a rebuild
only spends credits on lines that changed.
"""
import hashlib
import json
import os
import pathlib
import sys
import urllib.error
import urllib.request

key = os.environ.get('ELEVENLABS_API_KEY')
root = pathlib.Path(__file__).resolve().parents[2]
script = json.loads((root / 'game/data/voices.json').read_text(encoding='utf-8'))
cache = root / '.voice-cache'
cache.mkdir(exist_ok=True)
if not key:
    print('ELEVENLABS_API_KEY is not set: building with subtitles only')
    sys.exit(0)


def call(url, body=None):
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, headers={'xi-api-key': key, 'Content-Type': 'application/json'})
    with urllib.request.urlopen(request, timeout=180) as response:
        return response.read()


def clip(folder, name, ask, url, body):
    stored = cache / (hashlib.sha1(json.dumps(ask, ensure_ascii=False).encode()).hexdigest() + '.mp3')
    if not stored.exists():
        try:
            stored.write_bytes(call(url, body))
        except urllib.error.HTTPError as error:
            # The game still builds, with subtitles, if the account refuses the request.
            print('::warning::ElevenLabs %s: %s %s' % (name, error.code, error.read()[:300]))
            return
    target = root / 'game/assets' / folder
    target.mkdir(parents=True, exist_ok=True)
    (target / (name + '.mp3')).write_bytes(stored.read_bytes())
    print(folder, name, stored.stat().st_size)


try:
    voices = json.loads(call('https://api.elevenlabs.io/v1/voices'))['voices']
except urllib.error.HTTPError as error:
    print('::warning::ElevenLabs voices: %s %s' % (error.code, error.read()[:300]))
    sys.exit(0)

# each speaker gets a different voice of the right gender from the account
taken = []
cast = {}
for speaker, info in script['speakers'].items():
    fits = [v for v in voices if (v.get('labels') or {}).get('gender') == info['gender'] and v['voice_id'] not in taken]
    voice = (fits or voices)[0]
    cast[speaker] = voice['voice_id']
    taken.append(voice['voice_id'])
    print('cast', speaker, voice.get('name'))

for name, (speaker, text) in script['lines'].items():
    clip('voice', name, [cast[speaker], text],
         'https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128' % cast[speaker],
         {'text': text, 'model_id': 'eleven_multilingual_v2'})

for name, (text, seconds) in script['effects'].items():
    clip('sfx', name, [text, seconds], 'https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128',
         {'text': text, 'duration_seconds': seconds})
