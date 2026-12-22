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

- Four independent suspension contact points using chassis raycasts.
- Spring and damper response at each wheel.
- Per-wheel lateral and longitudinal tyre forces with a combined grip limit.
- Rear-wheel drive, brake distribution, steering-angle reduction at speed, aerodynamic downforce and drag.
- Chase camera with position and rotation lag.
- Spline-following opponent controller with look-ahead steering and corner-speed reduction.
- A separate AI car pawn that automatically receives the racing AI controller.
- Spline-based circuit builder that deforms an assigned licensed track module along the circuit centre line.
- Automatic ordered checkpoint placement from the circuit spline.
- Ordered checkpoint validation, lap timing, best-lap tracking and race-finish events.
- Synchronized race timer start after a countdown.
- Native touch HUD with left/right steering, throttle, brake, speed and lap-time readouts.
- Telemetry-driven engine pitch/volume and tyre-slip audio mixer components.

These are source-code systems, not a claim that a complete playable build has been tested. The C++ project still needs to be opened, compiled and tuned in Unreal Editor 5.8; vehicle hardpoints, collision, track spline, imported mesh assignments and Blueprint defaults must be authored and tested.

## Licensed starter assets

Run Tools/ImportLicensedAssets.py inside Unreal Editor 5.8 using Tools → Execute Python Script. It downloads and imports:
- A modern open-wheel formula car model with 3 LODs from tevy (CC0 1.0).
- An 83-piece modular formula car and Grand Prix circuit kit from 3DAssets.dev (CC0 1.0).

The script imports the GLB files through Unreal's Interchange pipeline into /Game/Vehicles/Source and /Game/Circuits/Source. The imported models still need to be assigned to the car Blueprint and circuit builder and assembled into the final race level. See ASSET_CREDITS.md.

## Audio

- Engine and tyre audio components are implemented and read vehicle telemetry. They still need suitable looped source samples assigned and tuned in Unreal.
- Tools/GenerateTeamRadio.py generates original engineer and race-control clips through ElevenLabs (eleven_v4, MP3 44.1 kHz). It requires a user-selected voice ID for each role and an API key supplied through environment variables. The script never stores credentials in source control.
- The voice clips have not yet been generated or imported into the game.

## Build status

There is no finished Unreal iOS IPA in this repository yet. An Unreal iOS package must be built with the matching Unreal Engine installation, Apple SDK and Xcode toolchain, then tested on real supported iPhones. The previous tiny SceneKit IPA is not the new Unreal game and must not be treated as a release.

## Development gates before release

1. Compile the Unreal C++ project and fix all engine-version/API issues.
2. Import the licensed assets, create the car Blueprint, assign a looped engine sample, and build the complete circuit from modular pieces.
3. Add race grid, start lights, AI field, position/order logic, pit lane and race results.
4. Add menus, settings, accessibility and polished race presentation.
5. Generate/import ElevenLabs radio clips and tune engine, tyre and ambience audio.
6. Profile GPU, CPU, memory, thermals and battery on A13-class devices; tune quality tiers.
7. Verify the iOS 27 SDK/Xcode packaging path and produce a real IPA only after successful device testing.

## Intellectual property

This is an original formula-style racing game, not an official Formula One product. No official F1, team or sponsor logos, protected liveries, broadcast graphics, commercial-game extracts or real-world circuit assets may be added without permission. Third-party assets must have a redistribution-compatible license recorded in ASSET_CREDITS.md.

## License

Original source code: MIT. Third-party assets retain their own licenses.
