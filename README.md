# FORMULA RACING

A mobile-first, original open-wheel circuit racing game built with **Unreal Engine 5.8** and C++.

This repository is being rebuilt as an actual Unreal project. The earlier Swift/SceneKit and Godot experiments are legacy prototypes, not the active game. The obsolete SceneKit IPA workflow has been retired so it cannot keep publishing the tiny prototype as if it were the new game.

## Engine and iPhone target

- Engine: Unreal Engine 5.8.
- Rendering: Unreal's iOS Metal renderer, with scalable mobile quality tiers.
- Intended device floor: Apple A13-class hardware and newer.
- Intended OS floor: iOS 27 and newer.
- The final iOS 27 SDK/Xcode toolchain and real-device performance still need verification before a distributable IPA can be claimed.
- Lumen is not part of the iOS rendering plan; Epic documents that Lumen is not supported on iOS. The visual target will use mobile-appropriate baked lighting, reflection captures, material detail, and carefully budgeted dynamic lighting.

## Implemented C++ foundations

- Dedicated box chassis collision separated from the imported car visual mesh.
- Four independent suspension contact points using chassis raycasts, with spring and damper response at each wheel.
- Per-wheel lateral and longitudinal tyre forces with a combined grip limit.
- Rear-wheel drive, brake distribution, steering-angle reduction at speed, aerodynamic downforce and drag.
- Chase camera with position and rotation lag.
- Spline-following opponent controller with look-ahead steering and corner-speed reduction.
- A separate AI car pawn that automatically receives the racing AI controller.
- Spline-based circuit builder that resamples the centre line into short modular road sections rather than stretching a single road mesh across an entire corner.
- Automatic ordered checkpoint placement from the circuit spline.
- Ordered checkpoint validation, lap timing, best-lap tracking and race-finish events.
- Live race-order calculation from lap count and spline progress.
- Synchronized race timer start after a countdown.
- Native touch HUD with steering, throttle, brake, speed, lap-time and position readouts.
- Telemetry-driven engine pitch/volume and tyre-slip audio mixer components.

These are source-code systems, not a claim that a complete playable build has been tested. The C++ project still needs to be opened, compiled and tuned in Unreal Editor 5.8; imported mesh assignments, collision, track geometry, vehicle hardpoints and real-device performance must be validated.

## Licensed starter assets and level assembly

Run these scripts in order inside Unreal Editor 5.8:

1. Tools/ImportLicensedAssets.py — downloads and imports a modern open-wheel formula car model with 3 LODs from tevy and an 83-piece modular circuit kit from 3DAssets.dev. Both sources are recorded as CC0 1.0 in ASSET_CREDITS.md.
2. Tools/BuildStarterCircuit.py — creates the original Grand Prix Circuit level, lays out the centre-line spline, assigns the imported car and track meshes, creates the player grid slot, places seven AI opponents, and adds outdoor lighting.

The scripts use Unreal's Interchange and Editor Python systems. The imported meshes are not bundled as binary files in this repository; the scripts fetch them from their licensed sources. The starter circuit is a development level that still needs art direction, scenery placement, collision review and performance tuning.

## Audio

- Engine and tyre audio components are implemented and read vehicle telemetry. They still need suitable looped source samples assigned and tuned in Unreal.
- Tools/GenerateTeamRadio.py generates original engineer and race-control clips through ElevenLabs (eleven_v4, MP3 44.1 kHz). It requires a user-selected voice ID for each role and an API key supplied through environment variables. The script never stores credentials in source control.
- The voice clips have not yet been generated or imported into the game.

## Build status

There is no finished Unreal iOS IPA in this repository yet. An Unreal iOS package must be built with the matching Unreal Engine installation, Apple SDK and Xcode toolchain, then tested on real supported iPhones. The previous tiny SceneKit IPA is not the new Unreal game and must not be treated as a release.

## Development gates before release

1. Compile the Unreal C++ project and fix all engine-version/API issues.
2. Run the two asset/level scripts, then review car scale, collision, suspension hardpoints and track module orientation in the editor.
3. Add start lights, full grid and classification rules, pit lane, race results and more advanced opponent tactics.
4. Add menus, settings, accessibility and polished race presentation.
5. Generate/import ElevenLabs radio clips and tune engine, tyre and ambience audio.
6. Profile GPU, CPU, memory, thermals and battery on A13-class devices; tune quality tiers.
7. Verify the iOS 27 SDK/Xcode packaging path and produce a real IPA only after successful device testing.

## Intellectual property

This is an original formula-style racing game, not an official Formula One product. No official F1, team or sponsor logos, protected liveries, broadcast graphics, commercial-game extracts or real-world circuit assets may be added without permission. Third-party assets must have a redistribution-compatible license recorded in ASSET_CREDITS.md.

## License

Original source code: MIT. Third-party assets retain their own licenses.
