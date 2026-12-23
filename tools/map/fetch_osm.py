#!/usr/bin/env python3
"""Downloads a piece of the real map (OpenStreetMap, ODbL): out.json.gz south,west,north,east"""
import gzip, json, sys, time, urllib.parse, urllib.request

BBOX = sys.argv[2]  # south,west,north,east
QUERY = f"""[out:json][timeout:180];
(
  way["highway"]({BBOX});
  way["building"]({BBOX});
  relation["building"]({BBOX});
  way["natural"="water"]({BBOX});
  relation["natural"="water"]({BBOX});
  way["waterway"]({BBOX});
  way["leisure"]({BBOX});
  way["landuse"]({BBOX});
  way["amenity"~"place_of_worship|school|hospital|university|marketplace|parking"]({BBOX});
  way["man_made"]({BBOX});
  way["barrier"="wall"]({BBOX});
  node["natural"="tree"]({BBOX});
  way["natural"~"wood|grassland|scrub|tree_row"]({BBOX});
  node["highway"]({BBOX});
  node["barrier"]({BBOX});
  node["amenity"]({BBOX});
  node["shop"]({BBOX});
  node["man_made"]({BBOX});
  node["place"]({BBOX});
);
out body geom;
"""
SERVERS = ["https://overpass-api.de/api/interpreter",
           "https://overpass.kumi.systems/api/interpreter",
           "https://overpass.private.coffee/api/interpreter"]

for attempt in range(9):
    url = SERVERS[attempt % len(SERVERS)]
    try:
        req = urllib.request.Request(url, urllib.parse.urlencode({"data": QUERY}).encode(),
                                     {"User-Agent": "FormulaRacingBuild/1.0 (github.com/Mustafa163m/FORMULA-RACING)"})
        raw = urllib.request.urlopen(req, timeout=240).read()
        data = json.loads(raw)
        if len(data["elements"]) < 500:
            raise ValueError("too few elements")
        break
    except Exception as e:
        print(url, e, file=sys.stderr)
        time.sleep(20)
else:
    sys.exit("no Overpass server answered")

with gzip.open(sys.argv[1], "wb") as f:
    f.write(json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode())
kinds = {}
for e in data["elements"]:
    t = e.get("tags", {})
    k = next((k for k in ("building", "highway", "natural", "waterway") if k in t), "other")
    kinds[k] = kinds.get(k, 0) + 1
print(len(data["elements"]), kinds)
