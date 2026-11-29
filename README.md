# Motion

Motion is a declarative animation library for iOS, Android, and React. Define a timeline once in [Motion JSON](shared/README.md) and bind its target IDs to SwiftUI or UIKit views, Android views, or React elements. The Swift package also provides a native result-builder DSL and requires iOS 16+ and Swift 6.

## One timeline across platforms

The **Arrival** demo reads [the same timeline file](shared/arrival.motion.json) on each platform. It lifts and tilts the pass, then springs the badge, title, details, and replay button into place. The file also defines an opacity-only sequence for Reduce Motion.

| Platform | Run Arrival | Library usage |
| --- | --- | --- |
| iOS | Open [MotionDemo.xcodeproj](Demo/MotionDemo.xcodeproj) in Xcode 16+, run the **MotionDemo** scheme, and select **Arrival**. | Use `MotionDocument` with the SwiftUI or UIKit player. |
| Android | Open [android](android) as a Gradle project in Android Studio and run the demo module. | See [Android](android/README.md). |
| React | In [web](web), run `npm ci` and `npm run dev`. | See [React](web/README.md). |

Bundle the JSON with your app and decode it before starting playback on iOS. Use the track strings with `.motionTarget(_:player:)` for SwiftUI and `MotionPlayer.bind(_:to:)` for UIKit. A single player can bind both kinds of target.

```swift
let player = MotionPlayer<String>()
let document = try MotionDocument(contentsOf: timelineURL)
// Connect the views for the document's target IDs before calling play.
try player.play(document)
```

Document playback reads the system Reduce Motion setting unless you pass an explicit value. A SwiftUI view can pass its local `accessibilityReduceMotion` environment value.

The runtimes use seconds, radians, and logical display units. Shared tests compare sampled properties across platforms. The view layout, fonts, and accessibility settings come from each host app.

## iOS demo gallery

Use **Replay** to rerun a scene and tap the current renderer name to switch between SwiftUI and UIKit. When iOS Reduce Motion is enabled, each demo uses a short opacity-only sequence. **Definition** shows the source used by the current scene, including the shared JSON in Arrival.

- **Spark Sequence** connects two mascot bounces to a full-screen card expansion and a four-part reveal.
- **Gate Pass** lifts a compact wallet card and unfolds it into a boarding pass.
- **Focus Session** lifts the dial and rotates its arc, then sends a pulse through the timer and session details.
- **Delivery Route** advances a parcel and progress line through the same waypoints before revealing the delivery confirmation.

Each native Swift example has separate view and timeline files under [Examples](Demo/MotionDemo/Examples).

## Install

In Xcode, use **File → Add Package Dependencies** and select the `project-c` checkout as a local package. Add the **Motion** product to your app target and use `import Motion`. A separate Swift package can declare `.package(path: "../project-c")` and depend on `.product(name: "Motion", package: "project-c")`.

## Declare a timeline

Use stable IDs to connect the declaration to views. This timeline starts the caption 80 milliseconds after the icon.

```swift
import Motion

enum Part: Hashable {
    case icon, caption
}

func entrance() -> MotionTimeline<Part> {
    MotionTimeline {
        MotionNode.stagger(delay: 0.08) {
            MotionNode.track(.icon) {
                MotionStep(duration: 0.25, easing: .easeOut) {
                    MotionEffect.translateY(from: 16, to: 0)
                    MotionEffect.rotateY(from: 0.35, to: 0)
                    MotionEffect.scale(from: 0.85, to: 1)
                }
            }
            MotionNode.track(.caption) {
                MotionStep(duration: 0.25, easing: .easeInOut) {
                    MotionEffect.opacity(from: 0, to: 1)
                }
            }
        }
    }
}
```

Top-level nodes and steps within each track run in order. Use `MotionNode.serial` to group steps across targets, `.parallel` to start children together, or `.stagger(delay:)` to offset each child's start. Effects within one step run together. An empty step can insert a delay in a track.

Effects include X/Y/Z translation in points, uniform and axis-specific scale, X/Y/Z rotation in radians, opacity in `0...1`, and background color using `MotionColor` with fixed sRGB components. A missing `from:` uses the preceding value of that property, or the target's starting value on its first use. Step timing defaults to `.linear`. Bézier presets, custom Bézier control points, and a spring with damping ratio and stiffness are also available.

## UIKit

Keep a player on the main actor and bind each view after you create it. The player holds weak references, so your view hierarchy remains responsible for their lifetime.

```swift
import Motion
import UIKit

@MainActor
final class EntrancePlayback {
    private let player = MotionPlayer<Part>()

    func connect(icon: UIView, caption: UIView) throws {
        try player.bind(icon, to: .icon)
        try player.bind(caption, to: .caption)
    }

    func play() throws {
        try player.play(entrance())
    }
}
```

## SwiftUI

Keep a player in `@StateObject` and attach `.motionTarget` to the views that should move. Start playback after the targets appear. The modifier composites the content and animated background into the view bounds before applying the projection.

```swift
import Motion
import SwiftUI

@MainActor
struct EntranceView: View {
    @StateObject private var player = MotionPlayer<Part>()
    @State private var errorMessage: String?

    var body: some View {
        VStack {
            Image(systemName: "sparkle")
                .motionTarget(.icon, player: player)
            Text("Welcome")
                .motionTarget(.caption, player: player)

            Button("Play entrance") {
                player.cancel()
                do {
                    try player.play(entrance())
                    errorMessage = nil
                } catch {
                    errorMessage = error.localizedDescription
                }
            }

            if let errorMessage {
                Text(errorMessage)
            }
        }
    }
}
```

## Mix SwiftUI and UIKit

Use the same `MotionPlayer<Part>` when attaching the SwiftUI caption and registering a UIKit icon, including an icon hosted in a representable. Register the UIKit view during setup and call `player.unbind(.icon)` when it is dismantled. Play the timeline after the SwiftUI caption appears and the UIKit view is registered.

```swift
// Apply this modifier to the SwiftUI caption.
Text("Welcome").motionTarget(Part.caption, player: player)

// In the UIKit view's setup and teardown, respectively.
try player.bind(iconView, to: .icon)
player.unbind(.icon)
```

To migrate existing code, change the player type from `SwiftUIMotionPlayer` or `UIKitMotionPlayer` to `MotionPlayer`. The legacy type names are still available.

## Playback

- A player runs one timeline at a time. `play` throws for an active run, unavailable targets, invalid values, or overlapping writes to the same property on the same target. Adjacent writes and concurrent writes to different properties are allowed.
- Use `repeating: .count(3)` for three total iterations or `repeating: .forever` until you call `cancel()`. Iterations restart from the run's captured pose. A finite run applies its final pose. Cancellation and target loss leave the last applied pose on the remaining targets. The optional completion receives `.finished`, `.cancelled`, or `.targetLost`.
- Transforms rotate about the view's center, then scale, translate, and project using an 800-point perspective. Geometry parity applies to the projected plane of the view.

## Tests

Run `swift test` for the scheduler, interpolation, playback, and projection tests. Run the full suite on macOS with an iOS Simulator to exercise both adapters.

```sh
xcrun simctl list devices booted
xcodebuild test -scheme Motion -destination 'platform=iOS Simulator,id=<UDID>'
```
