#!/usr/bin/env python3
"""Turns the map extracts into one circuit file for the game.

usage: build_circuit.py <circuit id> <osm.json.gz> <buildings.json.gz> <out.json>
Coordinates in the output are metres: x east, z south (Godot's ground plane).
"""
import collections, gzip, heapq, json, math, random, sys

# waypoints as (latitude, longitude); the lap visits them in order
def m(lat0, lon0, x, y):  # metres east/north of a reference point -> lat, lon
    return (lat0 + y / 110900, lon0 + x / (111320 * math.cos(math.radians(lat0))))

def px(a, b):  # a point picked on the 0.33 px/m planning picture of Adhamiya
    return m(33.375, 44.356, a / 0.33 - 2400, 1500 - b / 0.33)

def zy(a, b):  # the same for the planning picture of Palestine Street and Zayouna
    return m(33.345, 44.445, a / 0.17045 - 4200, 4400 - b / 0.17045)

ROUTES = {
    "adhamiya": {
        "origin": (33.3765, 44.3560),
        "waypoints": [px(*p) for p in [(1290, 455), (1190, 590), (1050, 690), (905, 610), (525, 308),
            (400, 135), (120, 178), (55, 310), (190, 465), (470, 828), (575, 1130), (700, 1200), (1000, 1390),
            (1303, 1272), (1436, 1115), (1370, 960), (1250, 755), (1400, 575), (1515, 520), (1430, 305), (1345, 300)]],
        "landmarks": [["shrine", 33.37990, 44.33795], ["hanifa", 33.37200, 44.35835], ["clock", 33.37208, 44.35934]],
        "reach": 270.0,
        "areas": [], "streets": [],
    },
    "palestine": {
        "origin": (33.345, 44.445),
        "waypoints": [zy(*p) for p in [(530, 718), (660, 845), (883, 1056), (805, 1142), (727, 1230),
            (1000, 1352), (1090, 1253), (1185, 1125), (1268, 995), (1080, 908), (937, 783), (766, 622), (641, 503),
            (560, 590), (490, 678)]],
        "landmarks": [],
        "reach": 210.0,
        # all of Zayouna (metres east/north of the origin) and the whole of Palestine Street
        "areas": [(150.0, -3450.0, 2300.0, -1450.0)],
        "streets": ["شارع فلسطين", "شارع الربيعي"],
    },
}

WEIGHT = {"motorway": 1, "trunk": .9, "primary": .8, "secondary": .85, "tertiary": .9,
          "residential": 2.2, "unclassified": 1.8, "service": 3.5, "living_street": 2.5}
WIDTH = {"motorway": 12, "trunk": 11, "primary": 10, "secondary": 9, "tertiary": 8, "residential": 6,
         "unclassified": 6, "living_street": 5, "service": 4, "pedestrian": 8, "footway": 2.2}

circuit_id, osm_file, building_file, out_file = sys.argv[1:5]
spec = ROUTES[circuit_id]
LAT0, LON0 = spec["origin"]
KX = 111320 * math.cos(math.radians(LAT0))

def xz(lat, lon):
    return (round((lon - LON0) * KX, 2), round(-(lat - LAT0) * 110900, 2))

elements = json.load(gzip.open(osm_file))["elements"]

# ---- the route -----------------------------------------------------------
pos, adj = {}, collections.defaultdict(list)
for e in elements:
    t = e.get("tags", {})
    h = t.get("highway", "").replace("_link", "")
    if h not in WEIGHT or "geometry" not in e:
        continue
    for n, g in zip(e["nodes"], e["geometry"]):
        pos[n] = xz(g["lat"], g["lon"])
    one = t.get("oneway") or ("yes" if t.get("junction") == "roundabout" else None)
    for a, b in zip(e["nodes"], e["nodes"][1:]):
        cost = math.dist(pos[a], pos[b]) * WEIGHT[h]
        if one != "-1":
            adj[a].append((cost, b))
        if one not in ("yes", "1", "true"):
            adj[b].append((cost, a))

def near(p, r=55):
    found = [n for n in adj if math.dist(pos[n], p) < r]
    return found or [min(adj, key=lambda n: math.dist(pos[n], p))]

def path(sources, targets):
    targets = set(targets)
    best = {n: 0 for n in sources}
    prev = {}
    queue = [(0, n) for n in sources]
    heapq.heapify(queue)
    while queue:
        c, n = heapq.heappop(queue)
        if c > best[n]:
            continue
        if n in targets:
            out = [n]
            while out[-1] in prev:
                out.append(prev[out[-1]])
            return out[::-1]
        for w, k in adj[n]:
            if c + w < best.get(k, 1e18):
                best[k] = c + w
                prev[k] = n
                heapq.heappush(queue, (c + w, k))
    sys.exit("no road between waypoints")

marks = [xz(*w) for w in spec["waypoints"]]
current, route = near(marks[0], 30), []
for k in range(1, len(marks) + 1):
    target = near(marks[k]) if k < len(marks) else [route[0]]
    target = [t for t in target if t not in current] or target
    leg = path(current, target)
    route += leg if not route else leg[1:]
    current = [leg[-1]]
line = [pos[n] for n in route]

def resample(points, step):
    out, need = [], 0.0
    for a, b in zip(points, points[1:] + points[:1]):
        d = math.dist(a, b)
        while need < d:
            f = need / d if d else 0
            out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
            need += step
        need -= d
    return out

# cut out-and-back spurs and tiny loops left by one-way streets
line = resample(line, 8.0)
i = 0
while i < len(line):
    for span in range(min(220, len(line) // 4), 4, -1):
        j = (i + span) % len(line)
        gap = math.dist(line[i], line[j])
        a1, a2 = line[i - 1], line[i]
        b1, b2 = line[j], line[(j + 1) % len(line)]
        opposite = ((a2[0] - a1[0]) * (b2[0] - b1[0]) + (a2[1] - a1[1]) * (b2[1] - b1[1])) < -0.85 * 64
        if gap < 32.0 or (gap < 60.0 and opposite):
            if j > i:
                del line[i + 1:j]
            else:
                line = line[j:i + 1]
                i = 0
            break
    i += 1
line = resample(line, 8.0)
for _ in range(14):
    n = len(line)
    line = [((line[i - 1][0] + 2 * line[i][0] + line[(i + 1) % n][0]) / 4,
             (line[i - 1][1] + 2 * line[i][1] + line[(i + 1) % n][1]) / 4) for i in range(n)]
line = resample(line, 9.0)
start = min(range(len(line)), key=lambda i: math.dist(line[i], marks[0]))
line = line[start:] + line[:start]
length = sum(math.dist(a, b) for a, b in zip(line, line[1:] + line[:1]))

# a grid of the line for quick "how far from the track" questions
CELL = 60.0
grid = collections.defaultdict(list)
for i, p in enumerate(line):
    grid[(int(p[0] // CELL), int(p[1] // CELL))].append(i)

def nearest(p, reach):
    cx, cz, r = int(p[0] // CELL), int(p[1] // CELL), int(reach // CELL) + 1
    best, at = 1e18, None
    for x in range(cx - r, cx + r + 1):
        for z in range(cz - r, cz + r + 1):
            for i in grid.get((x, z), ()):
                a, b = line[i], line[(i + 1) % len(line)]
                dx, dz = b[0] - a[0], b[1] - a[1]
                t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (dx * dx + dz * dz + 1e-9)))
                q = (a[0] + dx * t, a[1] + dz * t)
                d = math.dist(p, q)
                if d < best:
                    best, at = d, q
    return best, at

REACH = spec["reach"]
SHELL = 150.0  # buildings this far along a wanted street are kept

wanted = collections.defaultdict(list)
for e in elements:
    t = e.get("tags", {})
    if "highway" in t and "geometry" in e and (t.get("name:ar") or t.get("name")) in spec["streets"]:
        pts = [xz(g["lat"], g["lon"]) for g in e["geometry"]]
        for a, b in zip(pts, pts[1:]):
            for k in range(int(math.dist(a, b) // 40) + 1):
                f = k * 40 / (math.dist(a, b) + 1e-9)
                q = (a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f)
                wanted[(int(q[0] // SHELL), int(q[1] // SHELL))].append(q)

def listed(p):
    """Is this point inside a neighbourhood or beside a street we show whole?"""
    for x0, y0, x1, y1 in spec["areas"]:
        if x0 <= p[0] <= x1 and y0 <= -p[1] <= y1:
            return True
    cx, cz = int(p[0] // SHELL), int(p[1] // SHELL)
    return any(math.dist(p, q) < SHELL for x in (cx - 1, cx, cx + 1) for z in (cz - 1, cz, cz + 1)
               for q in wanted.get((x, z), ()))

# ---- water ---------------------------------------------------------------
def stitch(ways):
    ways = [list(w) for w in ways if len(w) > 1]
    rings = []
    while ways:
        ring = ways.pop()
        grown = True
        while grown and ring[0] != ring[-1]:
            grown = False
            for k, w in enumerate(ways):
                if ring[-1] == w[0]:
                    ring += w[1:]
                elif ring[-1] == w[-1]:
                    ring += w[::-1][1:]
                elif ring[0] == w[-1]:
                    ring = w[:-1] + ring
                elif ring[0] == w[0]:
                    ring = w[::-1][:-1] + ring
                else:
                    continue
                ways.pop(k)
                grown = True
                break
        rings.append(ring)
    return rings

water = []
for e in elements:
    t = e.get("tags", {})
    if t.get("natural") != "water" and t.get("waterway") != "riverbank":
        continue
    if e["type"] == "relation":
        outer = [[xz(g["lat"], g["lon"]) for g in mem["geometry"]] for mem in e.get("members", [])
                 if mem.get("role") != "inner" and mem.get("geometry")]
        water += stitch(outer)
    elif "geometry" in e:
        water.append([xz(g["lat"], g["lon"]) for g in e["geometry"]])
xs, zs = [p[0] for p in line], [p[1] for p in line]
box = (min(xs) - 500, max(xs) + 500, min(zs) - 500, max(zs) + 500)

def clip(ring):
    """Sutherland-Hodgman against the box around the lap."""
    for axis, sign, bound in ((0, 1, box[0]), (0, -1, box[1]), (1, 1, box[2]), (1, -1, box[3])):
        out = []
        for a, b in zip(ring, ring[1:] + ring[:1]):
            ina, inb = sign * (a[axis] - bound) >= 0, sign * (b[axis] - bound) >= 0
            if ina:
                out.append(a)
            if ina != inb:
                f = (bound - a[axis]) / (b[axis] - a[axis])
                out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
        ring = out
        if len(ring) < 3:
            return []
    return ring

def thin(ring, gap):
    out = [ring[0]]
    for p in ring[1:]:
        if math.dist(p, out[-1]) >= gap:
            out.append(p)
    if len(out) > 1 and math.dist(out[0], out[-1]) < gap:
        out.pop()
    return out

water = [thin(c, 8.0) for c in (clip(r[:-1] if r[0] == r[-1] else r) for r in water) if c]
water = [w for w in water if len(w) >= 3]

# ---- buildings -----------------------------------------------------------
def area(r):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(r, r[1:] + r[:1]))) / 2

def simplify(ring, tolerance=0.7):
    changed = True
    while changed and len(ring) > 3:
        changed = False
        for i in range(len(ring)):
            a, p, b = ring[i - 1], ring[i], ring[(i + 1) % len(ring)]
            dx, dz = b[0] - a[0], b[1] - a[1]
            d = abs(dx * (a[1] - p[1]) - dz * (a[0] - p[0])) / (math.hypot(dx, dz) + 1e-9)
            if d < tolerance:
                del ring[i]
                changed = True
                break
    return ring

WALL = 9.0
# half sizes of the hand-built landmarks, and how far around each the city is kept
SIZES = {"shrine": (80.0, 78.0, 430.0), "hanifa": (30.0, 26.0, 250.0), "clock": (5.0, 5.0, 150.0)}
marked = [(k, xz(lat, lon)) for k, lat, lon in spec["landmarks"]]
footprints = [(p[0], p[1], SIZES[k][0], SIZES[k][1]) for k, p in marked]
halos = [(p, SIZES[k][2]) for k, p in marked]
random.seed(11)
buildings = []
for b in json.load(gzip.open(building_file)):
    ring = [xz(lat, lon) for lon, lat in b["r"]]
    if ring[0] == ring[-1]:
        ring = ring[:-1]
    if len(ring) < 3:
        continue
    centre = (sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring))
    d, _ = nearest(centre, REACH)
    if any(abs(centre[0] - x) < hx and abs(centre[1] - z) < hz for x, z, hx, hz in footprints):
        continue  # the landmark itself is modelled by hand
    if d > REACH and not listed(centre) and not any(math.dist(centre, q) < r for q, r in halos):
        continue
    ring = simplify(ring)
    if len(ring) < 3 or area(ring) < 18:
        continue
    if d < WALL + 1.5:
        continue
    # the barrier stands a little wider than some real kerbs: push corners back
    moved = []
    for p in ring:
        e, q = nearest(p, 40.0)
        if e < WALL + 1.0:
            ux, uz = (p[0] - q[0]) / (e + 1e-9), (p[1] - q[1]) / (e + 1e-9)
            p = (q[0] + ux * (WALL + 1.0), q[1] + uz * (WALL + 1.0))
        moved.append(p)
    if area(moved) < 14:
        continue
    if b["h"]:
        h = float(b["h"])
    elif b["f"]:
        h = float(b["f"]) * 3.2
    elif area(moved) > 700:
        h = random.choice([7.2, 10.4, 10.4, 13.6])
    else:
        h = random.choice([3.8, 7.0, 7.0, 7.4, 10.2])
    buildings.append([round(h, 1), [round(v, 1) for p in moved for v in p]])

# ---- other streets, medians, green areas, street furniture ---------------
def keep(p, margin=0.0):
    return nearest(p, REACH)[0] < REACH + margin or listed(p)

def lane_width(t, h):
    try:
        lanes = int(t.get("lanes", ""))
        return min(max(lanes * 3.2, 4.0), 16.0)
    except ValueError:
        one = t.get("oneway") == "yes"
        return WIDTH[h] * (1.0 if one or h in ("residential", "service", "unclassified", "footway") else 1.3)

roads, signs, trees, green, lamps, signals, crossings = [], [], [], [], [], [], []
segments = []  # (a, b, direction, half width, way id, oneway, class)
node_way = {}
for e in elements:
    t = e.get("tags", {})
    if "highway" in t and "geometry" in e:
        h = t["highway"].replace("_link", "")
        if h not in WIDTH:
            continue
        pts = [xz(g["lat"], g["lon"]) for g in e["geometry"]]
        if not any(keep(p, 40.0) for p in pts):
            continue
        width = lane_width(t, h)
        one = t.get("oneway") == "yes" or t.get("junction") == "roundabout"
        roads.append([round(width, 1), 1 if t.get("bridge") else 0, [round(v, 1) for p in pts for v in p],
                      0 if h in ("footway", "pedestrian", "service", "residential", "living_street", "unclassified") else (1 if one else 2)])
        for n, a in zip(e["nodes"], pts):
            node_way.setdefault(n, []).append(len(segments))
        for k, (a, b) in enumerate(zip(pts, pts[1:])):
            L = math.dist(a, b)
            if L > 0.1 and h not in ("footway",):
                segments.append((a, b, ((b[0] - a[0]) / L, (b[1] - a[1]) / L), width / 2, e["id"], one, h))

seg_grid = collections.defaultdict(list)
for i, (a, b, *_) in enumerate(segments):
    steps = int(math.dist(a, b) // 40) + 1
    for k in range(steps + 1):
        cell = (int((a[0] + (b[0] - a[0]) * k / steps) // 50), int((a[1] + (b[1] - a[1]) * k / steps) // 50))
        if not seg_grid[cell] or seg_grid[cell][-1] != i:
            seg_grid[cell].append(i)

def around(p):
    cx, cz = int(p[0] // 50), int(p[1] // 50)
    return {i for x in (cx - 1, cx, cx + 1) for z in (cz - 1, cz, cz + 1) for i in seg_grid.get((x, z), ())}

def closest(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    f = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (dx * dx + dz * dz + 1e-9)))
    return (a[0] + dx * f, a[1] + dz * f)

# the central reservation: the gap between the two one-way halves of a street
medians, placed = [], collections.defaultdict(list)
for a, b, u, half, way, one, h in segments:
    if not one or h not in ("primary", "secondary", "tertiary", "trunk", "motorway", "residential", "unclassified"):
        continue
    L = math.dist(a, b)
    for k in range(int(L // 5.0) + 1):
        p = (a[0] + u[0] * k * 5.0, a[1] + u[1] * k * 5.0)
        best = None
        near_segments = around(p)
        for j in near_segments:
            c, d, v, other_half, other_way, other_one, other_h = segments[j]
            if other_way == way or not other_one or u[0] * v[0] + u[1] * v[1] > -0.9:
                continue
            q = closest(p, c, d)
            left = (u[1], -u[0])  # traffic keeps right, so the other half is on the left
            side = (q[0] - p[0]) * left[0] + (q[1] - p[1]) * left[1]
            dist = math.dist(p, q)
            if side > 0.5 * dist and dist < 34.0 and (best is None or dist < best[0]):
                best = (dist, q, other_half, other_way)
        if best is None:
            continue
        dist, q, other_half, other_way = best
        gap = dist - half - other_half
        if gap < 0.6 or gap > 24.0:
            continue
        ux, uz = (q[0] - p[0]) / dist, (q[1] - p[1]) / dist
        mid = (p[0] + ux * (half + gap / 2), p[1] + uz * (half + gap / 2))
        if not keep(mid):
            continue
        # leave the reservation open wherever a street crosses it
        crossed = False
        for j in around(mid):
            c, d, v, other_half2, *_ = segments[j]
            if abs(u[0] * v[0] + u[1] * v[1]) < 0.75 and math.dist(mid, closest(mid, c, d)) < other_half2 + 3.0:
                crossed = True
                break
        if crossed or nearest(mid, 40.0)[0] < 7.0:
            continue
        cell = (int(mid[0] // 10), int(mid[1] // 10))
        if any(math.dist(mid, o) < 4.0 for x in (cell[0] - 1, cell[0], cell[0] + 1)
               for z in (cell[1] - 1, cell[1], cell[1] + 1) for o in placed.get((x, z), ())):
            continue
        placed[cell].append(mid)
        medians.append([round(mid[0], 1), round(mid[1], 1), round(u[0], 3), round(u[1], 3), round(min(gap, 20.0), 1)])

def road_at(p):
    """Direction and width of the street under a point."""
    best = None
    for j in around(p):
        a, b, u, half, *_ = segments[j]
        d = math.dist(p, closest(p, a, b))
        if best is None or d < best[0]:
            best = (d, u, half)
    return best

for e in elements:
    t = e.get("tags", {})
    if e["type"] == "way" and "geometry" in e:
        kind = None
        if t.get("landuse") in ("grass", "meadow", "village_green", "recreation_ground", "forest", "orchard") \
                or t.get("leisure") in ("park", "garden") or t.get("natural") in ("wood", "scrub", "grassland"):
            kind = 0
        elif t.get("leisure") == "pitch":
            kind = 1
        pts = [xz(g["lat"], g["lon"]) for g in e["geometry"]]
        if kind is not None and len(pts) > 3 and pts[0] == pts[-1] and any(keep(p) for p in pts):
            ring = pts[:-1]
            if area(ring) > 25:
                green.append([kind, [round(v, 1) for p in ring for v in p]])
        if t.get("natural") == "tree_row":
            for a, b in zip(pts, pts[1:]):
                for k in range(int(math.dist(a, b) // 8) + 1):
                    f = k * 8 / (math.dist(a, b) + 1e-9)
                    q = (a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f)
                    if keep(q):
                        trees.append(q)
    elif e["type"] == "node" and "lat" in e:
        name = t.get("name:ar") or t.get("name")
        p = xz(e["lat"], e["lon"])
        if not keep(p):
            continue
        kind = t.get("highway")
        under = road_at(p) if kind in ("traffic_signals", "crossing") else None
        if t.get("natural") == "tree":
            trees.append(p)
        elif kind == "street_lamp":
            lamps.append(p)
        elif kind == "traffic_signals" and under:
            signals.append([p[0], p[1], round(under[1][0], 3), round(under[1][1], 3), round(under[2], 1)])
        elif kind == "crossing" and under:
            crossings.append([p[0], p[1], round(under[1][0], 3), round(under[1][1], 3), round(under[2], 1)])
        elif name and ("shop" in t or "amenity" in t) and nearest(p, 45.0)[0] < 45.0 and len(name) < 34:
            # map notes that are not the name of a place
            junk = {"don't open it", "Loading", "Ahmed", "AR", "max"}
            if name not in junk and all(math.dist(p, (s[1], s[2])) > 12 for s in signs):
                signs.append([name, p[0], p[1]])

# canals are drawn on the map as lines: give them their width
for e in elements:
    t = e.get("tags", {})
    if t.get("waterway") in ("canal", "river") and "geometry" in e and not t.get("tunnel") and spec["streets"]:
        pts = thin([xz(g["lat"], g["lon"]) for g in e["geometry"]], 25.0)
        if len(pts) < 2 or not any(box[0] < p[0] < box[1] and box[2] < p[1] < box[3] for p in pts):
            continue
        for a, b in zip(pts, pts[1:]):
            L = math.dist(a, b)
            ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
            a2, b2 = (a[0] - ux, a[1] - uz), (b[0] + ux, b[1] + uz)
            water.append([(a2[0] - uz * 13, a2[1] + ux * 13), (b2[0] - uz * 13, b2[1] + ux * 13),
                          (b2[0] + uz * 13, b2[1] - ux * 13), (a2[0] + uz * 13, a2[1] - ux * 13)])

data = {
    "length": round(length),
    "points": [round(v, 2) for p in line for v in p],
    "buildings": buildings,
    "roads": roads,
    "water": [[round(v, 1) for p in w for v in p] for w in water],
    "signs": signs,
    "trees": [round(v, 1) for p in trees for v in p],
    "medians": medians,
    "green": green,
    "lamps": [round(v, 1) for p in lamps for v in p],
    "signals": signals,
    "crossings": crossings,
    "landmarks": [[k, *xz(lat, lon)] for k, lat, lon in spec["landmarks"]],
}
with open(out_file, "w") as f:
    json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
print(circuit_id, "lap", round(length), "m, buildings", len(buildings), "roads", len(roads),
      "water", len(water), "signs", len(signs), "trees", len(trees), "medians", len(medians),
      "green", len(green), "lamps", len(lamps), "signals", len(signals), "crossings", len(crossings))
