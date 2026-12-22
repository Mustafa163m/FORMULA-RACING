# FORMULA RACING

An original 3D open-wheel racing game project targeting iPhone.

## Active iOS project

The current build target is the native iOS project in `iOS/`, implemented in Swift + SceneKit. It is designed to be built on a GitHub-hosted macOS runner with Xcode; no local Mac is needed to start a cloud build.

The older Unreal and Godot folders are experimental scaffolding from earlier technical explorations. They are not the active iOS build target.

## Current prototype scope

- 3D circuit environment with an oval race surface, curbs and simple scenery
- Player-controlled open-wheel car with acceleration, braking and steering
- Chase camera and landscape touch controls
- Basic opponent car movement
- Speed and lap HUD

This is an early playable-prototype codebase, not a finished commercial racing game. The current car, circuit and scenery use procedural placeholder geometry. It does not yet include realistic licensed car models, detailed circuits, recorded engine sounds, announcer voice, full race rules, or production-grade vehicle physics.

## Build from GitHub

The workflow at `.github/workflows/build-ios.yml` runs on pushes affecting `iOS/` and can also be started manually from the repository's Actions tab.

It:
1. Starts a GitHub-hosted macOS runner.
2. Installs XcodeGen and generates the Xcode project from `iOS/project.yml`.
3. Builds the iOS app for a generic iPhone device target.
4. Packages an **unsigned IPA** and uploads it as a workflow artifact.

The first build must complete successfully before an IPA can be claimed as available. Unsigned output is not directly installable on an iPhone. Device installation requires signing with a compatible Apple certificate and provisioning profile. Keep signing materials private; never commit certificates, passwords, or provisioning profiles to this public repository. GitHub's documented approach is to store signing material in protected Actions secrets.

## Downloading the build

After a successful workflow run:
- Open the repository's **Actions** tab.
- Open the completed **Build FORMULA RACING iOS** run.
- Download the `FORMULA-RACING-unsigned-IPA` artifact.

The workflow also publishes the IPA as an asset in a GitHub prerelease named `FORMULA RACING iOS Build N` (tag `ios-build-N`). This is still an **unsigned** build and cannot be installed until signed with a matching certificate and provisioning profile.

## Target and performance

The deployment target is iOS 17.0, so newer iOS versions are included. Performance on A13-class devices must be measured on real hardware before setting final graphics quality or frame-rate promises.

## Intellectual property and assets

This is an original formula-style racing project, not an official Formula One product. Do not add protected F1/team logos, real team liveries, broadcast graphics, branded circuits, or ripped game assets without permission. Any third-party asset added later must be documented in `ASSET_CREDITS.md` with its license and attribution requirements.

## Roadmap

- [x] Create a native iOS project structure
- [x] Add a first SceneKit racing prototype
- [x] Add a cloud macOS build workflow
- [x] Verify a successful GitHub Actions compile and unsigned IPA packaging
- [ ] Improve track geometry, barriers, scenery and lighting
- [x] Add wheel animation, off-track slowdown and lap-finish handling
- [ ] Add race start, checkpoints, reliable lap counting and results
- [ ] Add AI opponents with racing lines and difficulty
- [ ] Add original engine, tire and environment audio
- [ ] Add properly licensed high-quality vehicle and circuit assets
- [ ] Profile and optimize on an A13 iPhone
- [ ] Configure private signing secrets and produce a verified signed IPA

## License

Original source code: MIT. Third-party assets, if added later, retain their own licenses.
