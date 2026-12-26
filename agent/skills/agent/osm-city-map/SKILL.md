---
name: osm-city-map
description: Turn a real street or district into accurate game data and a 3D model using OpenStreetMap. Use for maps, circuits and cities.
---
# Real streets from OpenStreetMap

1. `osm_search("Palestine Street, Baghdad")` gives a bounding box. Check the area is the right one.
2. `osm_fetch` saves roads, buildings, trees, lamps and landmarks of that box to
   `game/data/osm/<name>.json`. Coordinates are metres: x east, y north, from the box centre.
   Keep the box small enough (about 1 to 2 km); split long streets into several files.
3. Build from that file only: road centre lines and widths, building outlines and floors
   (`levels` when mapped, otherwise say it was assumed).
4. For the 3D model write `game/blender/<name>.py` that reads the JSON and builds meshes,
   then call `blender_run` (see the blender-headless skill).
5. OpenStreetMap has no facades, colours or signs for most places. Do not claim an exact
   copy; list what is missing in `docs/research/<name>.md`.
6. Credit "© OpenStreetMap contributors" (ODbL) in the game or its docs.
