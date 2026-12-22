import json, struct, sys
for path in sys.argv[1:]:
    data = open(path, 'rb').read()
    print('=====', path, len(data), 'bytes', data[:4])
    if data[:4] != b'glTF':
        print(data[:200]); continue
    n = struct.unpack('<I', data[12:16])[0]
    j = json.loads(data[20:20 + n])
    print('used', j.get('extensionsUsed'), 'required', j.get('extensionsRequired'))
    print('materials', [m.get('name') for m in j.get('materials', [])])
    print('images', [(i.get('name'), i.get('mimeType')) for i in j.get('images', [])])
    print('animations', len(j.get('animations', [])))
    acc = j.get('accessors', [])
    nodes = j.get('nodes', [])
    for k, node in enumerate(nodes[:400]):
        extra = {x: node[x] for x in ('translation', 'rotation', 'scale', 'children') if x in node}
        if 'mesh' in node:
            prims = j['meshes'][node['mesh']]['primitives']
            a = acc[prims[0]['attributes']['POSITION']]
            extra['min'] = [round(v, 2) for v in a.get('min', [])]
            extra['max'] = [round(v, 2) for v in a.get('max', [])]
            extra['tris'] = sum(acc[p['indices']]['count'] // 3 for p in prims if 'indices' in p)
        print(k, node.get('name'), extra)
