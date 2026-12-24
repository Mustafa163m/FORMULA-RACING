"""Short trial clips so a voice can be chosen by ear before the whole script is recorded.

Tries the expressive model on the voices the account can actually use.
"""
import json
import os
import pathlib
import urllib.error
import urllib.request

key = os.environ['ELEVENLABS_API_KEY']
out = pathlib.Path('samples')
out.mkdir(exist_ok=True)
log = []


def note(text):
    print(text, flush=True)
    log.append(text)


def call(path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request('https://api.elevenlabs.io' + path, data=data,
                                     headers={'xi-api-key': key, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(request, timeout=180) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        note('failed %s: %s %s' % (path.split('?')[0], error.code, error.read()[:300]))
        return None


raw = call('/v1/user/subscription')
if raw:
    plan = json.loads(raw)
    note('plan %s, used %s of %s characters' % (plan.get('tier'), plan.get('character_count'), plan.get('character_limit')))

voices = json.loads(call('/v1/voices') or b'{"voices":[]}')['voices']
for v in voices:
    labels = v.get('labels') or {}
    note('voice %s | %s | %s | %s' % (v.get('name'), labels.get('gender'), labels.get('accent'), v.get('category')))

# native Arabic speakers from the shared library, if this plan may use them
library = []
raw = call('/v1/shared-voices?language=ar&gender=male&page_size=12&sort=usage_character_count_1y')
if raw:
    for v in json.loads(raw).get('voices', []):
        note('library %s | %s | %s' % (v.get('name'), v.get('accent'), v.get('use_case')))
    library = json.loads(raw).get('voices', [])

picks = []
iraqi = [v for v in library if 'iraq' in str(v.get('accent', '')).lower()]
for v in (iraqi + [v for v in library if v not in iraqi])[:4]:
    added = call('/v1/voices/add/%s/%s' % (v['public_owner_id'], v['voice_id']), {'new_name': 'trial ' + v['name'][:20]})
    if added and len(picks) < 2:
        picks.append(('arabic', json.loads(added)['voice_id'], v['name']))
males = [v for v in voices if (v.get('labels') or {}).get('gender') == 'male']
for v in males[:4 - len(picks)]:
    picks.append(('account', v['voice_id'], v['name']))

lines = {
    'commentator': '[shouting] [excited] يا ساتر! يا ساتر! شوفوا شلون عبر خط النهاية! بطلنا الأوووول!',
    'manager': '[warmly] هله بيك يابه، نورت الكراج. [chuckles] هاي سيارتك... دير بالك عليها، ها؟ [serious] وأريد منك الكاس.',
}
index = []
for n, (kind, voice_id, name) in enumerate(picks, 1):
    for line, text in lines.items():
        audio = call('/v1/text-to-speech/%s?output_format=mp3_44100_128' % voice_id,
                     {'text': text, 'model_id': 'eleven_v3', 'voice_settings': {'stability': 0.0}})
        if audio:
            file = 'voice%d-%s.mp3' % (n, line)
            (out / file).write_bytes(audio)
            index.append('%s = %s (%s)' % (file, name, kind))
note('\n'.join(index) or 'no samples made')
(out / 'log.txt').write_text('\n'.join(log), encoding='utf-8')
