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

# the voices the user picked from the trial clips; any other of the right gender stands in
WANTED = {'boss': 'George', 'host': 'Charlie', 'engineer': 'Sarah'}
# how each line is acted; the expressive model reads these as directions, not words
ACTING = {
    'welcome': '[warmly]', 'upgraded': '[happy]', 'champion': '[excited] [proud]', 'season_over': '[sighs] [warmly]',
    'start': '[shouting] [excited]', 'gained': '[excited]', 'lost': '[serious]', 'fastest': '[excited]',
    'lastlap': '[urgent] [shouting]', 'win': '[shouting] [excited]', 'finish': '[relieved]',
    'offtrack': '[worried]', 'crash': '[shocked]', 'grid': '[excited]', 'winner': '[shouting] [excited]',
    'podium': '[excited]',
}

def allowance(when):
    try:
        info = json.loads(call('https://api.elevenlabs.io/v1/user/subscription'))
        print('ElevenLabs credits %s: %s of %s used' % (when, info.get('character_count'), info.get('character_limit')))
    except Exception as error:  # a key without that permission still speaks
        print('ElevenLabs credits %s: not readable (%s)' % (when, type(error).__name__))


allowance('before')
taken = []
cast = {}
for speaker, info in script['speakers'].items():
    fits = [v for v in voices if (v.get('labels') or {}).get('gender') == info['gender'] and v['voice_id'] not in taken]
    named = [v for v in fits if str(v.get('name', '')).startswith(WANTED.get(speaker, '?'))]
    voice = (named or fits or voices)[0]
    cast[speaker] = voice['voice_id']
    taken.append(voice['voice_id'])
    print('cast', speaker, voice.get('name'))

recorded = root / 'game/recorded'
for name, (speaker, text) in script['lines'].items():
    real = recorded / (name + '.mp3')
    if real.exists():
        # a line a person recorded always beats a generated one
        target = root / 'game/assets/voice'
        target.mkdir(parents=True, exist_ok=True)
        (target / real.name).write_bytes(real.read_bytes())
        print('voice', name, 'recorded by a person')
        continue
    base = name.rsplit('_', 1)[0] if name[-1].isdigit() else name
    acted = (ACTING.get(base, '[serious]' if name.startswith('brief_') else '') + ' ' + text).strip()
    url = 'https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128' % cast[speaker]
    clip('voice', name, [cast[speaker], acted, 'eleven_v3'], url,
         {'text': acted, 'model_id': 'eleven_v3', 'voice_settings': {'stability': 0.0 if '!' in text else 0.5}})
    if not (root / 'game/assets/voice' / (name + '.mp3')).exists():
        # accounts without the expressive model still get a voice
        clip('voice', name, [cast[speaker], text], url, {'text': text, 'model_id': 'eleven_multilingual_v2'})

for name, (text, seconds) in script['effects'].items():
    clip('sfx', name, [text, seconds], 'https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128',
         {'text': text, 'duration_seconds': seconds})
allowance('after')
