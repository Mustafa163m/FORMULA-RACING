#!/usr/bin/env python3
"""Keeps the outline, height and floors of every building, nothing else."""
import gzip, json, sys

data = json.load(open(sys.argv[1]))
out, sources = [], {}
for f in data["features"]:
    g, p = f["geometry"], f["properties"]
    polys = [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"] if g["type"] == "MultiPolygon" else []
    for poly in polys:
        ring = [[round(x, 6), round(y, 6)] for x, y in poly[0]]
        out.append({"r": ring, "h": p.get("height"), "f": p.get("num_floors")})
    for s in p.get("sources") or []:
        sources[s.get("dataset")] = sources.get(s.get("dataset"), 0) + 1
with gzip.open(sys.argv[2], "wb") as fh:
    fh.write(json.dumps(out, separators=(",", ":")).encode())
print("overture buildings", len(out), "with height", sum(1 for b in out if b["h"]), sources)
