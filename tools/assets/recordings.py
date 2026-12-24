"""Crowd noise recorded at real sporting events, in place of the generated kind.

Both recordings are released under CC0 on freesound.org. If the site cannot be
reached the generated sounds stay.
"""
import pathlib
import re
import urllib.request

root = pathlib.Path(__file__).resolve().parents[2]
SOUNDS = {
    # Dutch football ground, by Sandermotions
    'crowd': 'https://freesound.org/people/Sandermotions/sounds/494350/',
    # a winning goal, by FoolBoyMedia
    'cheer': 'https://freesound.org/s/397434/',
}


def get(url):
    request = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
    with urllib.request.urlopen(request, timeout=90) as response:
        return response.read()


for name, page in SOUNDS.items():
    try:
        html = get(page).decode('utf-8', 'replace')
        if 'Creative Commons 0' not in html and 'publicdomain/zero' not in html:
            raise ValueError('licence on the page is not CC0')
        found = re.search(r'https://cdn\.freesound\.org/previews/[\w/.-]+-hq\.mp3', html)
        if not found:
            raise ValueError('no audio link on the page')
        data = get(found.group(0))
        target = root / 'game/assets/sfx'
        target.mkdir(parents=True, exist_ok=True)
        (target / (name + '.mp3')).write_bytes(data)
        print('real recording', name, len(data))
    except Exception as error:  # the build goes on with what it already has
        print('::warning::recording %s: %s' % (name, error))
