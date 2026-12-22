# FORMULA RACING

An original 3D formula-style racing game prototype built with **Godot 4**, with development and play-testing targeted at iPhone through **Xogot**.

## Current status
This repository is being migrated from an Unreal Engine scaffold to Godot because the developer is working from an iPhone only. The active project is in `GodotProject/`. The Unreal files at the repository root are legacy scaffolding and are not part of the active game.

The first milestone is a playable 3D racing vertical slice: an original circuit, a controllable open-wheel prototype car, chase camera, touch controls, speed display, and lap/checkpoint foundation. It is not yet a finished AAA game, and no licensed commercial vehicle/track assets or recorded announcer voices are included.

## Open and run on iPhone
1. Install **Xogot: Godot for iPad & iPhone** from the App Store.
2. Import the project folder `GodotProject` into Xogot. Xogot supports importing projects from GitHub through Working Copy, or through Files/iCloud.
3. Open `project.godot` and run the main scene.
4. Use the on-screen left/right and accelerator/brake controls in landscape orientation.

Xogot's current app listing describes native iPhone support, 2D/3D editing, scripting, and in-app project testing. Availability of specific export/share features may depend on the Xogot plan and current app version.

## Controls
- Hold **ACCEL** to accelerate.
- Hold **BRAKE** to slow down / reverse.
- Hold **LEFT** or **RIGHT** to steer.

## Technical direction
- Godot 4 / GDScript
- Mobile renderer and scalable materials
- Procedural prototype track and vehicle geometry initially, to avoid unlicensed assets
- Touch-first landscape HUD
- Target profile: iPhone 11 (A13) and newer; actual frame rate and compatibility must be tested on device

## Asset and IP policy
The project uses an original identity. Do not add Formula One logos, real team liveries, protected circuit branding, broadcast graphics, or ripped game assets without permission. Any third-party asset added later must be listed in `ASSET_CREDITS.md` with its license and attribution requirements.

## Roadmap
- [x] Godot project structure and mobile-first direction
- [ ] Playable 3D driving prototype
- [ ] Refined track mesh, barriers, scenery and lighting
- [ ] Better suspension, grip, braking and tire behavior
- [ ] Race start, checkpoints, lap timing and results
- [ ] AI opponents
- [ ] Original engine, tire and environment audio
- [ ] Vehicle/track art pass using properly licensed assets
- [ ] iPhone performance profiling and quality settings
- [ ] Native iOS export and distribution workflow

## License
Original source code: MIT. Third-party assets, if added, retain their own licenses.
