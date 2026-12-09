# Lanes for iOS

The `Lanes` Swift package plays Lanes timelines on iOS 16 and later with Swift 6. Declare a timeline with the native result-builder DSL or decode a [Lanes JSON](../shared/README.md) file, then bind its target IDs to SwiftUI or UIKit views. The package manifest is [Package.swift](../Package.swift) at the repository root, and the sources are in [Sources/Lanes](Sources/Lanes).

## Install

In Xcode, use **File → Add Package Dependencies**, choose **Add Local…**, and select the repository root. Add the **Lanes** product to your app target and use `import Lanes`. A separate Swift package can declare `.package(path: "../lanes")` and depend on `.product(name: "Lanes", package: "lanes")`.

## Run the demo

Open [LanesDemo.xcodeproj](Demo/LanesDemo.xcodeproj) in Xcode 16 or later and run the **LanesDemo** scheme.

### Demo gallery

Tap **Timeline** to open the lane chart and playback controls. The chart draws one row per target with a bar for each step, lights the bars that are writing at the playhead, and lists their properties below. Replay, pause, play in either direction, or scrub to see the same moment on every row. Tap the current renderer name to switch between SwiftUI and UIKit. When iOS Reduce Motion is enabled, each demo uses a short opacity-only sequence. **Definition** shows the source used by the current scene, including the shared JSON in Arrival.

- **Spark Sequence** connects two mascot bounces to a full-screen card expansion and a four-part reveal.
- **Gate Pass** lifts a compact wallet card and unfolds it into a boarding pass.
- **Focus Session** lifts the dial and rotates its arc, then sends a pulse through the timer and session details.
- **Delivery Route** advances a parcel and progress line through the same waypoints before revealing the delivery confirmation.

Each native Swift example has separate view and timeline files under [Examples](Demo/LanesDemo/Examples).

<p align="center"><img src="../docs/media/ios-demo.gif" width="320" alt="The iOS demo opening Arrival from the scene list"></p>

## Play a JSON timeline

To play a shared JSON timeline, bundle the file with your app and decode it before starting playback on iOS. Connect its target IDs with `.laneTarget(_:timeline:)` for SwiftUI or `timeline.bind(_:to:)` for UIKit.

```swift
let document = try LanesDocument(contentsOf: timelineURL)
let timeline = document.timeline(reduceMotion: UIAccessibility.isReduceMotionEnabled)
// Connect the views for the document's target IDs.
try timeline.play()
```

A SwiftUI view can pass its local `accessibilityReduceMotion` environment value when selecting the document's timeline.


## Declare a timeline

Use stable IDs to connect the declaration to views. This timeline bounces the icon twice, then starts the caption 80 milliseconds after the icon's next movement begins.

```swift
import Lanes

enum Part: Hashable {
    case icon, caption
}

func entrance() -> Timeline<Part> {
    Timeline(playback: .serial) {
        Lane(target: .icon, playCount: 2) {
            Motion(easing: .easeOut, duration: 0.16)
                .translateY(to: -18)
                .scale(to: 1.1)
            Motion(easing: .spring(dampingRatio: 0.68, stiffness: 220), duration: 0.36)
                .translateY(to: 0)
                .scale(to: 1)
        }
        Timeline(playback: .stagger(delay: 0.08)) {
            Lane(target: .icon) { Motion().rotateY(from: 0.3) }
            Lane(target: .caption) {
                Motion().translateY(from: 16).opacity(from: 0)
            }
        }
    }
}
```

`Timeline` can contain lanes and nested timelines. Its default `playback` is `.serial`. Use `.parallel` to start children together or `.stagger(delay:)` to offset their start times.

`Lane` runs its motions in order against one target. `playCount` counts the first play and defaults to `1`. Each repeat uses the same inherited starting values and any explicit `from:` values. While a lane repeats, its affected properties are reserved for that lane through the end of its last iteration.

`Motion` is one timed animation. Chained properties animate together, using a shared easing and duration. `Motion()` defaults to 0.3 seconds and `.easeInOut`. Use `Motion(duration:)` without any chained properties for a hold. Translations use points, rotations use radians, opacity ranges from 0 to 1, and background colors use `MotionColor` in sRGB.

Supply either endpoint or both. An omitted endpoint uses the property's preceding value, or its captured starting value on first use. For example, `.opacity(from: 0)` animates from zero to the target's inherited opacity.


## UIKit

Pass a UIKit view directly to a standalone lane. Lanes holds view bindings weakly.

```swift
try Lane(view: iconView, playCount: 2) {
    Motion(easing: .easeOut, duration: 0.18).translateY(to: -18)
    Motion(duration: 0.32).translateY(to: 0)
}.play()
```

A timeline accepts lanes whose targets are UIKit views. For a timeline with stable IDs, bind the views before playing it.

```swift
import Lanes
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

Keep the timeline in `@State` so its bindings and playhead survive body updates. Start playback after the targets appear. For a standalone lane, attach `.laneTarget(lane)` to its view.

```swift
import Lanes
import SwiftUI

@MainActor
struct EntranceView: View {
    @State private var timeline = entrance()
    @State private var errorMessage: String?

    var body: some View {
        VStack {
            Image(systemName: "sparkle")
                .laneTarget(.icon, timeline: timeline)
            Text("Welcome")
                .laneTarget(.caption, timeline: timeline)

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
Text("Welcome").laneTarget(Part.caption, timeline: timeline)

// In the UIKit view's setup and teardown, respectively.
try timeline.bind(iconView, to: .icon)
timeline.unbind(.icon)
```

## Playback

- `play()` starts or resumes from the current position. `pause()` holds the last rendered frame. `seek(seconds)` applies a frame immediately, clamps to `0...duration()`, and preserves the running or paused state. Use `currentTime` and `isPlaying` to read the playhead.
- `backward.play()` traverses the same frames toward time zero. Use `forward.play()` to switch direction explicitly. Forward playback at the end restarts at zero, and backward playback at zero starts at the end.
- Copies of a lane or timeline share their target bindings and playhead. Construct a new declaration for independent playback. When grouping declarations, register SwiftUI views with the parent timeline or pass UIKit views directly to the lanes.
- Cancellation and target loss leave the last rendered frame on the remaining targets. The optional completion receives `.finished`, `.cancelled`, or `.targetLost`. To share one playback session across bindings you manage yourself, use `MotionPlayer` and `play(on:)`.
- `intervals()` returns when each step writes which properties, grouped by target. A repeating lane lists each iteration. The demo's lane chart draws from it.
- Transforms rotate about the view's center, then scale, translate, and project using an 800-point perspective. Geometry parity applies to the projected plane of the view.

## Tests

From the repository root, run `swift test` for the scheduler, interpolation, playback, and projection tests. Run the full suite on macOS with an iOS Simulator to exercise both adapters.

```sh
xcrun simctl list devices booted
xcodebuild test -scheme Lanes -destination 'platform=iOS Simulator,id=<UDID>'
```
