# Motion

Motion is a dependency-free Swift package for declarative iOS animation. `Package.swift` defines one library product and module named `Motion`, with Swift tools 6.0 and iOS 16 as the minimum deployment target. [README.md](README.md) contains installation instructions and consumer examples for both frameworks.

## Code map

- `Sources/Motion/MotionTimeline.swift` and `MotionEffect.swift` define the public result-builder DSL. A `MotionTimeline<ID>` describes effects against stable target IDs and can be reused in either framework.
- `MotionSchedule.swift`, `MotionEasing.swift`, `MotionGeometry.swift`, and `MotionPlayback.swift` handle validation, scheduling, interpolation, projection, and the run lifecycle. These files build on Linux.
- `UIKitMotionPlayer.swift` binds weak `UIView` references. `SwiftUIMotionPlayer.swift` registers views through `.motionTarget(_:player:)` while they are mounted. These adapters, the display-link clock, and Core Graphics conversion are guarded by `#if os(iOS)`.
- `Demo/MotionDemo.xcodeproj` is the runnable iOS demo. Each directory in `Demo/MotionDemo/Examples` contains one scene view and its timeline. Both renderers use that timeline, and the Definition sheet reads the complete timeline source bundled by the Xcode target.
- `Tests/MotionTests` contains XCTest coverage for the core, each adapter, and parity between UIKit and SwiftUI.

## Behavior to preserve

- Keep timing and interpolation in the shared core. Sequential offsets accumulate child durations. Staggered offsets are `index × delay`, and the group ends when its last child finishes. Represent property intervals as half-open so adjacent writes are allowed. Expand uniform scale into XYZ before checking for overlapping writes.
- Keep playback and UI mutations on the main actor. Capture starting values once per run, use absolute elapsed time for sampling, and keep the last applied frame on cancellation or target loss. Apply the exact final frame on finite completion and clear the run before invoking its completion handler.
- Apply only the affected channels. Tie each run to the registrations captured at the start so a replacement view cannot receive frames from an earlier run. UIKit and SwiftUI share centered planar projection and premultiplied linear-sRGB interpolation. Keep framework-specific rendering and lifecycle code in the adapters.

## Validation

Run `swift test` from the package root for the platform-independent suite. Use an injected `MotionClock` for deterministic tests of playback and frame boundaries.

On macOS with Xcode, run the iOS suite on a booted Simulator to validate SDK compilation and both adapters.

```sh
xcrun simctl list devices booted
xcodebuild test -scheme Motion -destination 'platform=iOS Simulator,id=<UDID>'
```

Report Linux test results and iOS SDK or Simulator results separately. Update README examples when a change affects how consumers declare or play a timeline.
