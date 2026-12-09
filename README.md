# Motion

[![CI](https://github.com/seu0313/project-c/actions/workflows/ci.yml/badge.svg)](https://github.com/seu0313/project-c/actions/workflows/ci.yml)

Motion is a declarative animation library for iOS, Android, and React. Define a timeline once in [Motion JSON](shared/README.md) and bind its target IDs to SwiftUI or UIKit views, Android views, or React elements. The Swift package also provides a native result-builder DSL and requires iOS 16+ and Swift 6.

## One timeline across platforms

The **Arrival** demo reads [the same timeline file](shared/arrival.motion.json) on each platform. It lifts and tilts the pass, then springs the badge, title, details, and replay button into place. The file also defines an opacity-only sequence for Reduce Motion.

| Platform | Run Arrival | Library usage |
| --- | --- | --- |
| iOS | Open [MotionDemo.xcodeproj](Demo/MotionDemo.xcodeproj) in Xcode 16+, run the **MotionDemo** scheme, and select **Arrival**. | Decode a `MotionDocument` and play its timeline. |
| Android | Open [android](android) as a Gradle project in Android Studio and run the demo module. | See [Android](android/README.md). |
| React | In [react](react), run `npm ci` and `npm run dev`. | See [React](react/README.md). |

Bundle the JSON with your app and decode it before starting playback on iOS. Connect its track IDs with `.motionTarget(_:timeline:)` for SwiftUI or `timeline.bind(_:to:)` for UIKit.

```swift
let document = try MotionDocument(contentsOf: timelineURL)
let timeline = document.timeline(reduceMotion: UIAccessibility.isReduceMotionEnabled)
// Connect the views for the document's target IDs.
try timeline.play()
```

A SwiftUI view can pass its local `accessibilityReduceMotion` environment value when selecting the document's timeline.

The runtimes use seconds, radians, and logical display units. Shared tests compare sampled properties across platforms. The view layout, fonts, and accessibility settings come from each host app.

The Arrival demos on all three platforms provide play, pause, backward playback, and a slider that seeks in seconds.

## iOS demo gallery

Open the playback panel with the sliders icon to replay, pause, play in either direction, or scrub to a time. Tap the current renderer name to switch between SwiftUI and UIKit. When iOS Reduce Motion is enabled, each demo uses a short opacity-only sequence. **Definition** shows the source used by the current scene, including the shared JSON in Arrival.

- **Spark Sequence** connects two mascot bounces to a full-screen card expansion and a four-part reveal.
- **Gate Pass** lifts a compact wallet card and unfolds it into a boarding pass.
- **Focus Session** lifts the dial and rotates its arc, then sends a pulse through the timer and session details.
- **Delivery Route** advances a parcel and progress line through the same waypoints before revealing the delivery confirmation.

Each native Swift example has separate view and timeline files under [Examples](Demo/MotionDemo/Examples).

## Install

In Xcode, use **File → Add Package Dependencies** and select the `project-c` checkout as a local package. Add the **Motion** product to your app target and use `import Motion`. A separate Swift package can declare `.package(path: "../project-c")` and depend on `.product(name: "Motion", package: "project-c")`.

## Declare a timeline

Use stable IDs to connect the declaration to views. This timeline bounces the icon twice, then starts the caption 80 milliseconds after the icon's next movement begins.

```swift
import Motion

enum Part: Hashable {
    case icon, caption
}

func entrance() -> Timeline<Part> {
    Timeline(playback: .serial) {
        Track(target: .icon, playCount: 2) {
            Motion(easing: .easeOut, duration: 0.16)
                .translateY(to: -18)
                .scale(to: 1.1)
            Motion(easing: .spring(dampingRatio: 0.68, stiffness: 220), duration: 0.36)
                .translateY(to: 0)
                .scale(to: 1)
        }
        Timeline(playback: .stagger(delay: 0.08)) {
            Track(target: .icon) { Motion().rotateY(from: 0.3) }
            Track(target: .caption) {
                Motion().translateY(from: 16).opacity(from: 0)
            }
        }
    }
}
```

`Timeline` can contain tracks and nested timelines. Its default `playback` is `.serial`. Use `.parallel` to start children together or `.stagger(delay:)` to offset their start times.

`Track` runs its motions in order against one target. `playCount` counts the first play and defaults to `1`. Each repeat uses the same inherited starting values and any explicit `from:` values. While a track repeats, its affected properties are reserved for that track through the end of its last iteration.

`Motion` is one timed animation. Chained properties animate together, using a shared easing and duration. `Motion()` defaults to 0.3 seconds and `.easeInOut`. Use `Motion(duration:)` without any chained properties for a hold. Translations use points, rotations use radians, opacity ranges from 0 to 1, and background colors use `MotionColor` in sRGB.

Supply either endpoint or both. An omitted endpoint uses the property's preceding value, or its captured starting value on first use. For example, `.opacity(from: 0)` animates from zero to the target's inherited opacity.

Existing `MotionTimeline`, `MotionNode`, and `MotionStep` declarations can migrate incrementally. They are aliases for the types used by this DSL, and the effect builder is still available.
After `import Motion`, use type names directly, such as `MotionPlayer` or `MotionTimeline`. Swift resolves a `Motion.` prefix to the new `Motion` type.

## UIKit

Pass a UIKit view directly to a standalone track. Motion holds view bindings weakly.

```swift
try Track(view: iconView, playCount: 2) {
    Motion(easing: .easeOut, duration: 0.18).translateY(to: -18)
    Motion(duration: 0.32).translateY(to: 0)
}.play()
```

A timeline accepts tracks whose targets are UIKit views. For a timeline with stable IDs, bind the views before playing it.

```swift
import Motion
import UIKit

@MainActor
final class EntrancePlayback {
    private let timeline = entrance()

    func connect(icon: UIView, caption: UIView) throws {
        try timeline.bind(icon, to: .icon)
        try timeline.bind(caption, to: .caption)
    }

    func play() throws {
        try timeline.play()
    }
}
```

## SwiftUI

Keep the timeline in `@State` so its bindings and playhead survive body updates. Start playback after the targets appear. For a standalone track, attach `.motionTarget(track)` to its view.

```swift
import Motion
import SwiftUI

@MainActor
struct EntranceView: View {
    @State private var timeline = entrance()
    @State private var errorMessage: String?

    var body: some View {
        VStack {
            Image(systemName: "sparkle")
                .motionTarget(.icon, timeline: timeline)
            Text("Welcome")
                .motionTarget(.caption, timeline: timeline)

            Button("Play") { perform { try timeline.play() } }
            Button("Pause") { timeline.pause() }
            Button("Seek to 0.25 seconds") { perform { try timeline.seek(0.25) } }
            Button("Play backward") { perform { try timeline.backward.play() } }

            if let errorMessage {
                Text(errorMessage)
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
```

## Mix SwiftUI and UIKit

Use the same `Timeline<Part>` when attaching the SwiftUI caption and registering a UIKit icon, including an icon hosted in a representable. Register the UIKit view during setup and call `timeline.unbind(.icon)` when it is dismantled. Play the timeline after both targets are connected.

```swift
// Apply this modifier to the SwiftUI caption.
Text("Welcome").motionTarget(Part.caption, timeline: timeline)

// In the UIKit view's setup and teardown, respectively.
try timeline.bind(iconView, to: .icon)
timeline.unbind(.icon)
```

## Playback

- `play()` starts or resumes from the current position. `pause()` holds the last rendered frame. `seek(seconds)` applies a frame immediately, clamps to `0...duration()`, and preserves the running or paused state. Use `currentTime` and `isPlaying` to read the playhead.
- `backward.play()` traverses the same frames toward time zero. Use `forward.play()` to switch direction explicitly. Forward playback at the end restarts at zero, and backward playback at zero starts at the end.
- Copies of a track or timeline share their target bindings and playhead. Construct a new declaration for independent playback. When grouping declarations, register SwiftUI views with the parent timeline or pass UIKit views directly to the tracks.
- Cancellation and target loss leave the last rendered frame on the remaining targets. The optional completion receives `.finished`, `.cancelled`, or `.targetLost`. `MotionPlayer` and `play(on:)` remain available for existing callers that manage bindings separately.
- Transforms rotate about the view's center, then scale, translate, and project using an 800-point perspective. Geometry parity applies to the projected plane of the view.

## Tests

Run `swift test` for the scheduler, interpolation, playback, and projection tests. Run the full suite on macOS with an iOS Simulator to exercise both adapters.

```sh
xcrun simctl list devices booted
xcodebuild test -scheme Motion -destination 'platform=iOS Simulator,id=<UDID>'
```
