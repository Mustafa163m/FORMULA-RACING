---
name: blender-headless
description: Build 3D models with a Blender Python script run without a screen, export .glb and preview renders. Use for any 3D asset task.
---
# Blender without a screen

- Put the script in `game/blender/<name>.py`, then call `blender_run` with that path.
- The script runs with no network. It may read files under `game/data/` using paths
  relative to the project root, and must write only into `os.environ["OUT_DIR"]`.
- Export with `bpy.ops.export_scene.gltf(filepath=..., export_format="GLB")`.
  Files end up in `game/models/<script name>/`.
- For a preview, add a camera and a sun, use `scene.render.engine = "CYCLES"`,
  `scene.cycles.samples = 24`, 960x540, and save `preview.png` in OUT_DIR.
- Start clean: `bpy.ops.wm.read_factory_settings(use_empty=True)`.
- iPhone budget: merge meshes that share a material, keep a district under about
  300k triangles and a car under 80k. Print triangle counts at the end of the script.
- Build in stages and run after each stage; read the printed errors and fix them.

The machine has **Blender 5.2 LTS**: old 4.x API names may fail. Before modelling, read
`blender/blender-core` (5.x API changes), then the skill that matches the job, for example
`blender/blender-pbr-materials`, `blender/blender-geometry-nodes` or
`blender/blender-game-optimization`. For look and quality read `blender/3d-art-director`,
and judge the preview render with `blender/3d-review`. Those skills may mention helper
scripts or a live Blender connection that are not installed here: use `blender_run`.
