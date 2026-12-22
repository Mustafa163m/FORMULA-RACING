# FORMULA RACING

An original Formula-style racing game project built for Unreal Engine 5, with iOS as a target platform.

> **Current status: foundation / prototype scaffold.** This repository is not yet a finished 1 GB mobile game, signed iOS app, or AAA release. It contains the initial Unreal C++ project structure and a physics-driven prototype pawn. Production-quality cars, tracks, audio, UI, AI, optimization, and device testing still require licensed assets and work inside Unreal Editor/Xcode.

## Direction
- Unreal Engine 5 C++ project
- iOS-first performance profile; target devices are A13-class and newer, subject to real-device profiling
- Original game identity and fictional teams/vehicles; no unlicensed F1 branding, logos, team liveries, circuits, or audio
- Physics prototype with touch-friendly throttle and steering input hooks
- Expandable race flow: practice, qualifying, race, timing, standings and AI opponents

## Open the project
1. Install a compatible Unreal Engine 5 release and its iOS support components.
2. Clone this repository.
3. Right-click `FormulaRacing.uproject` and generate IDE project files (if offered).
4. Open the project in Unreal Editor and allow C++ compilation.
5. Create a vehicle Blueprint derived from `AFormulaCarPawn`, assign a suitable static mesh with collision, and set up the camera.
6. Create a GameMode using `AFormulaRacingGameMode` and assign the vehicle Blueprint as the default pawn.
7. Create a test track and use mobile-compatible materials and rendering features.

## Prototype controls
- `Throttle`: positive to accelerate, negative to brake/reverse
- `Steer`: negative left, positive right
- `Handbrake`: optional action

The project includes keyboard mappings for editor testing. For iOS, add on-screen touch controls in UMG and route their values to the pawn's Blueprint-callable input functions.

## Asset policy
Use only assets whose licenses permit inclusion and redistribution. Record each asset's name, author, source URL, license, and modifications in `ASSET_CREDITS.md`. Do not reuse commercial racing-game extracts, official F1 branding, team liveries, tracks, broadcast graphics, or recordings without permission.

## iOS reality check
A13 and iOS 27 compatibility cannot be guaranteed by source code alone. Validate against the exact Unreal version, Apple SDK/Xcode version, rendering path, memory use, thermal behavior, and sustained frame rate on physical devices. Desktop features such as Lumen and Nanite are not assumed in the mobile profile.

## Roadmap
- [x] Initial Unreal project and C++ module
- [x] Physics-driven vehicle pawn foundation
- [ ] Vehicle mesh, wheel setup, suspension and tire model
- [ ] Track environment and race barriers
- [ ] Touch HUD, cockpit/third-person camera options
- [ ] Lap timing, checkpoints, grid and race state
- [ ] AI opponents and difficulty
- [ ] Engine/tyre/ambience audio mix
- [ ] Mobile scalability, profiling and thermal tests
- [ ] iOS packaging, signing and device validation

## License
Project source is provided under the MIT License. Third-party assets may have separate licenses; see `ASSET_CREDITS.md`.
