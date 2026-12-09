# Changelog

## 0.1.0 (Unreleased)

The first release under the Lanes name. Nothing has been published to a package registry yet.

### Changed

- Renamed the library from Motion to Lanes. The Swift package, module, and product are `Lanes`, the Android modules are `lanes-core` and `lanes-view` in `io.github.seu0313.lanes`, and the npm package is `@lanes/react`.
- Renamed the Swift `Track` type to `Lane`, `Timeline.track` to `Timeline.lane`, and `Track(view:)` to `Lane(view:)`.
- Renamed the entry points after the library: `MotionDocument` is `LanesDocument` on every platform, the Android timelines are `ViewTimeline` and `ComposeTimeline`, the SwiftUI and Compose target modifier is `laneTarget`, and the React hooks are `useLanes`, `useLanesPlayer`, and `useLanesTarget`. Lower-level value and playback types keep the `Motion` prefix.
- Renamed the JSON node type `"track"` to `"lane"` in the Lanes JSON v1 contract. Shared files use the `.lanes.json` extension.
- Moved the Swift sources, tests, and the LanesDemo app into `ios/`. `Package.swift` stays at the repository root.
- Removed the `MotionTimeline`, `MotionNode`, `MotionStep`, `MotionNodeBuilder`, and `MotionStepBuilder` aliases.

### Added

- Lanes Studio in `studio/`, a browser editor and Figma importer that exports Lanes JSON. Studio files use the `.lanes-project.json` and `.lanes-scene.json` extensions.
- Continuous integration for Swift on Linux, the iOS Simulator, Android, React, Studio, and Studio export parity across Swift, Android, and React.
- `lanes-compose`, a Jetpack Compose adapter with `rememberTimeline` and `Modifier.laneTarget`. It applies frames in the draw phase and shares the View adapter's projection. The Android demo adds a Compose version of Arrival.
- Code DSLs for Kotlin and TypeScript with the Swift DSL's `Timeline`, `Lane`, and `Motion` structure, including `playCount`. Kotlin chains properties on `Motion(easing, duration)`, and TypeScript lists them in motion objects. Both build Lanes JSON through `LanesDocument(...)` and add a public `MotionEasing` with the Swift easing cases.
- An optional lane `playCount` in Lanes JSON v1, implemented in all three runtimes with the Swift semantics and covered by the parity fixture.
- Step intervals for timeline displays: `Timeline.intervals()` in Swift, `MotionSchedule.intervals` and the timelines' `intervals` on Android, and `CompiledMotion.intervals` in TypeScript. The demos on every platform draw a lane chart from them.
- Maven publication metadata for the Android libraries, JitPack configuration, and npm package metadata.
