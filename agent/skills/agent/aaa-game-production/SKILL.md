---
name: aaa-game-production
description: Plan and build a high quality 3D game in stages with measurable quality gates. Use for any big game mission (new game, new world, major feature).
---
# Building toward AAA quality

No team of this kind reaches the level of a large studio. Aim for the best result that can
be checked, and say what is still missing.

## Stages (one phase each; a fixer runs after each)
1. Research: references, real measurements, rules of the genre. -> docs/research/
2. Design: one page per system with numbers (speeds, sizes, budgets). -> docs/design/
3. Core loop first: controls, camera, physics, one playable level. Headless test for each.
4. Content: tracks, vehicles, buildings from Blender scripts, built from real data.
5. Systems: AI opponents, weather, sky, audio code, menus, saving.
6. Polish: feel (camera, feedback), performance, settings, bugs.

## Quality gates (put them in tests where possible)
- The game loads with no script or shader error; a simulated race/level can be finished.
- iPhone 11 Pro Max budget: 60 fps target, under 1,500 draw calls, under 1M visible
  triangles, texture memory under 1 GB.
- Every system has settings, a fallback for missing assets and no hard-coded paths.

## A new game
Create it under `projects/<name>/` with its own `project.godot`, `scripts/`, `tests/`.
run_checks loads and tests it. The iOS build of a new project is a separate step the owner
asks for.

## Read next
list_skills("godot"), list_skills("game design"), list_skills("blender modeling"),
list_skills("shader"), list_skills("game performance").
