# Motion

Motion is a declarative iOS animation library for UIKit and SwiftUI. Define a timeline once and run it against views in either framework. It requires iOS 16+, Swift 6, and has no external dependencies.

## Demo app

Open [Demo/MotionDemo.xcodeproj](Demo/MotionDemo.xcodeproj) in Xcode 16 or newer. Select the **MotionDemo** scheme and an iOS Simulator, then press **Run**. The app uses the local package from this checkout.

Open **App Interfaces → Spark Sequence** for the full-screen choreography. A character bounces twice before its white card expands to cover the display. Four content elements follow at 100 ms intervals. The scene plays when opened. Use the top **Replay** button to see the character entrance again or the adjacent menu to switch renderers. When iOS Reduce Motion is enabled, the same scene uses a short opacity-only timeline.

Three other coordinated screens are available under **App Interfaces**. **Inbox Refresh** staggers message arrivals, **Now Playing** brings in artwork and a queue, and **Checkout Confirmation** reveals a success indicator and receipt. The same content runs in both modes. The UIKit mode hosts the content in child views and animates them with `UIKitMotionPlayer`.

Use **Timing**, **Effects**, and **Playback** for smaller examples. Each scenario shows what to watch for, the cycle duration, and the playback result. Open **Definition** to view and copy the Swift timeline and its helpers. The demo bundles the file it compiles, so the displayed code follows the implementation.

Use **Once**, **3×**, or **Loop** to change repetition. In **Cancel Mid-Flight**, tap **Cancel** while the tiles move and check that they hold their pose. In **Target Loss**, tap **Remove Center** during playback and check that **Target Lost** appears and the side tiles stop. Use **Reset** to restore the stage and try again.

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
    private let player = UIKitMotionPlayer<Part>()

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
    @StateObject private var player = SwiftUIMotionPlayer<Part>()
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
