# Lanes

Lanes plays declarative animation timelines across iOS, Android, and React. The Swift package exposes one `Lanes` library with Swift tools 6.0 and iOS 16 as the minimum deployment target. Its manifest is [Package.swift](Package.swift) at the root and its sources are in `ios/`. [README.md](README.md) gives an overview, and each platform directory has its own README with setup and consumer examples.

## Code map

- `ios/Sources/Lanes/Timeline.swift` and `Motion.swift` define the Swift DSL. A `Timeline<ID>` groups `Lane`s and nested timelines. Each `Motion` applies its chained properties together.
- `shared/` contains the versioned JSON format documentation, the Arrival timeline, and the cross-platform sampling fixture. `ios/Sources/Lanes/LanesDocument.swift` decodes the same format into the existing Swift timeline.
- `MotionSchedule.swift`, `MotionEasing.swift`, `MotionGeometry.swift`, and `MotionPlayback.swift` handle validation, scheduling, interpolation, projection, and the run lifecycle. These files build on Linux.
- `TimelinePlaybackControls.swift` gives iOS lanes and timelines their own controls and target bindings. `MotionPlayer.swift` shares one playback session across weak `UIView` bindings and mounted SwiftUI targets. The iOS adapters, display-link clock, and Core Graphics conversion are guarded by `#if os(iOS)`.
- `ios/Demo/LanesDemo.xcodeproj` is the runnable iOS demo. Scene views live in `ios/Demo/LanesDemo/Examples`. The Definition sheet shows the bundled timeline source. Arrival bundles the JSON directly from `shared/`.
- `android/` contains the Kotlin runtime, the `Timeline`, `Lane`, and `Motion` DSL in `TimelineDsl.kt`, the `LanesDocument.timeline()` view adapter, the `lanes-compose` adapter (`rememberTimeline` and `Modifier.laneTarget`), and the native demo with View and Compose screens. `react/` contains the TypeScript runtime, the `Timeline`, `Lane`, and `LanesDocument` DSL in `src/dsl.ts`, the `useLanes` hook, and the web demo. The Kotlin and TypeScript DSLs build Lanes JSON trees, so keep them in step with the Swift DSL and the JSON contract. Both demos expose the same transport controls as iOS.
- `ios/Tests/LanesTests` contains XCTest coverage for the core, each adapter, and parity between UIKit and SwiftUI.
- `studio/` contains Lanes Studio, the browser editor and Figma importer that author Lanes JSON. It imports the TypeScript core from `react/src` and has its own [AGENTS.md](studio/AGENTS.md). Timing and projection changes belong in the runtimes, not in Studio.

## Behavior to preserve

- Keep timing and interpolation in the shared core. Sequential offsets accumulate child durations. Staggered offsets are `index × delay`, and the group ends when its last child finishes. Represent property intervals as half-open so adjacent writes are allowed. Expand uniform scale into XYZ before checking for overlapping writes. Store one cycle per repeating lane (`playCount`) and reserve its affected channels until its final iteration ends.
- Keep playback and UI mutations on the main actor. Capture starting values once, and sample the same schedule for seeks and both playback directions. Pause, cancellation, and target loss leave the last applied frame. Stop the clock before invoking completion. Direct playback keeps its baselines after completion so it can reverse or seek.
- Apply only the affected channels. Tie each run to the registrations captured at the start so a replacement view cannot receive frames from an earlier run. UIKit and SwiftUI share centered planar projection and premultiplied linear-sRGB interpolation. Keep framework-specific rendering and lifecycle code in the adapters.
- Keep the JSON contract and sampled results aligned across runtimes. Use the shared parity fixture to verify changes to timing, inherited endpoints, easing, color, or reduced-motion selection. Bundle shared demo definitions directly from `shared/`.

## Validation

Run `swift test` from the package root for the platform-independent suite. Use an injected `MotionClock` for deterministic tests of playback and frame boundaries. Run the Android, React, and Studio test and build commands in their respective READMEs. Run `npm run test:parity` in `studio/` when a change affects the JSON contract or sampling, to compare Studio exports across Swift, Android, and React.

On macOS with Xcode, run the iOS suite on a booted Simulator to validate SDK compilation and both adapters.

```sh
xcrun simctl list devices booted
xcodebuild test -scheme Lanes -destination 'platform=iOS Simulator,id=<UDID>'
```

Report Linux test results and iOS SDK or Simulator results separately. Update README examples when a change affects how consumers declare or play a timeline.
