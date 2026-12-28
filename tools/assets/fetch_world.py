"""People (Microsoft Rocketbox, MIT), props and skies (Poly Haven, CC0)."""
import io
import json
import pathlib
import time
import urllib.request

from PIL import Image

out = pathlib.Path(__file__).resolve().parents[2] / 'game/assets'
AGENT = 'FormulaRacingBuild/1.0 (github.com/Mustafa163m/FORMULA-RACING)'
ROCKETBOX = 'https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/'
PEOPLE = {
    'Business_Male_01': ('Professions', 'm005', True),
    'Female_Adult_01': ('Adults', 'f001', True),
    'Male_Adult_08': ('Adults', 'm014', True),
    'Delivery_Male_01': ('Professions', 'm112', False),
    'Male_Adult_02': ('Adults', 'm003', True),
    'Male_Adult_05': ('Adults', 'm009', True),
    'Male_Adult_10': ('Adults', 'm024', True),
    'Male_Adult_12': ('Adults', 'm007', False),
    'Female_Adult_05': ('Adults', 'f005', True),
    'Female_Adult_11': ('Adults', 'f011', True),
}
MOVES = ['idle_neutral_01', 'idle_neutral_02', 'idle_neutral_03', 'gestic_talk_neutral_01', 'gestic_talk_relaxed_01',
         'cheer_01', 'cheer_03', 'claphands_01', 'wave_01', 'cell_phone_textmessage', 'crouch_idle', 'crouch_gestic']
# these travel across the floor: they come from the folder that keeps the travel
WALKS = ['walk_neutral']
PROPS = {'metal_tool_chest': '2k', 'barrel_03': '2k', 'wooden_crate_02': '2k', 'propane_tank': '2k',
         'boulder_01': '4k', 'rock_face_01': '4k'}
# 4K skies: 8K ones took hundreds of MB of memory and stalled every screen change
SKIES = {'sky': ['kloofendal_48d_partly_cloudy_puresky'],
         'sky_dusk': ['kloppenheim_06_puresky', 'kloofendal_43d_clear_puresky'],
         'sky_night': ['dikhololo_night', 'satara_night'],
         'sky_harbour': ['kloppenheim_02_puresky', 'kloofendal_43d_clear_puresky'],
         'sky_mountain': ['drakensberg_solitary_mountain', 'kloofendal_43d_clear_puresky']}
# extra ground scans, each with an already downloaded one to stand in if missing
GROUNDS = {'aerial_beach_01': 'gravel_floor', 'rocky_terrain_02': 'aerial_grass_rock'}


def get(url):
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={'User-Agent': AGENT})
            with urllib.request.urlopen(request, timeout=300) as response:
                return response.read()
        except Exception:
            if attempt == 2:
                raise
            time.sleep(5)


def sidecar(path, normal=False):
    """Ask Godot to compress the texture for the GPU, with mipmaps."""
    path.with_name(path.name + '.import').write_text(
        '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\ncompress/mode=2\n'
        'compress/high_quality=true\ncompress/normal_map=%d\nmipmaps/generate=true\n' % (1 if normal else 0))


for name, (group, code, opacity) in PEOPLE.items():
    folder = out / 'people' / name
    folder.mkdir(parents=True, exist_ok=True)
    base = ROCKETBOX + 'Avatars/%s/%s/' % (group, name)
    (folder / (name + '.fbx')).write_bytes(get(base + 'Export/%s.fbx' % name))
    wanted = ['body_color', 'body_normal', 'head_color', 'head_normal'] + (['opacity_color'] if opacity else [])
    for part in wanted:
        image = Image.open(io.BytesIO(get(base + 'Textures/%s_%s.tga' % (code, part))))
        if part == 'opacity_color':
            target = folder / ('%s_%s.png' % (code, part))
            image.convert('RGBA').save(target)
        else:
            target = folder / ('%s_%s.jpg' % (code, part))
            image.convert('RGB').save(target, quality=95)
        sidecar(target, 'normal' in part)
    print('person', name)

(out / 'people/anim').mkdir(parents=True, exist_ok=True)
for sex in 'mf':
    for folder_name, move in [('static', m) for m in MOVES] + [('xy', m) for m in WALKS]:
        data = get(ROCKETBOX + 'Animations/all_animations_max_motextr_%s/%s_%s.max.fbx' % (folder_name, sex, move))
        (out / 'people/anim' / ('%s_%s.fbx' % (sex, move))).write_bytes(data)
        print('motion', sex, move, len(data))

for prop, size in PROPS.items():
    try:
        files = json.loads(get('https://api.polyhaven.com/files/' + prop))['gltf'][size]['gltf']
        folder = out / 'props' / prop
        folder.mkdir(parents=True, exist_ok=True)
        (folder / (prop + '.gltf')).write_bytes(get(files['url']))
        for relative, entry in files['include'].items():
            target = folder / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(get(entry['url']))
            if target.suffix.lower() in ('.jpg', '.png'):
                sidecar(target, '_nor' in target.name)
        print('prop', prop)
    except Exception as error:
        print('::warning::prop %s skipped: %s' % (prop, error))

for ground, stand_in in GROUNDS.items():
    for part in ('diff', 'nor_gl', 'rough'):
        target = out / 'textures' / ('%s_%s.jpg' % (ground, part))
        try:
            target.write_bytes(get('https://dl.polyhaven.org/file/ph-assets/Textures/jpg/4k/%s/%s_%s_4k.jpg' % (ground, ground, part)))
        except Exception as error:
            print('::warning::ground %s %s: %s, using %s' % (ground, part, error, stand_in))
            target.write_bytes((out / 'textures' / ('%s_%s.jpg' % (stand_in, part))).read_bytes())
        sidecar(target, part == 'nor_gl')
    print('ground', ground)

for name, choices in SKIES.items():
    for choice in choices:
        try:
            data = get('https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/%s_4k.hdr' % choice)
            (out / (name + '.hdr')).write_bytes(data)
            # kept at full float quality: block compression bands a sunset badly
            (out / (name + '.hdr.import')).write_text(
                '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\ncompress/mode=3\nmipmaps/generate=false\n')
            print('sky', name, choice, len(data))
            break
        except Exception as error:
            print('::warning::sky %s skipped: %s' % (choice, error))
