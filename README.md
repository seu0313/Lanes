# Lanes

[![CI](https://github.com/seu0313/lanes/actions/workflows/ci.yml/badge.svg)](https://github.com/seu0313/lanes/actions/workflows/ci.yml)

Lanes plays one animation timeline on native iOS, Android, and web views with the same values at every moment. Declare the motion in code or write a single [Lanes JSON](shared/README.md) file, and bind its target IDs to SwiftUI or UIKit views, Android Views, or React elements. Every platform can play, pause, seek, and reverse the timeline, and each file can carry a reduced-motion variant. [Lanes Studio](studio/README.md), a browser editor and Figma importer for the same JSON, is a work in progress.

```mermaid
flowchart LR
    figma[Figma frames] -->|Lanes Studio Importer| studio["Lanes Studio (WIP)"]
    studio -->|export| json[".lanes.json"]
    dsl["Code DSL · Swift, Kotlin, TypeScript"] --> ios & android & react
    json --> ios[iOS · SwiftUI and UIKit]
    json --> android[Android · Views and Compose]
    json --> react[React · DOM]
```

<!-- Media to add: docs/media/studio.gif (editing Arrival in Studio) and docs/media/arrival.gif (Arrival playing on iOS, Android, and the web side by side). -->

## Why Lanes

Lanes animates the views your app already renders. A timeline is data, so the same file drives each platform, and a shared parity fixture checks that the Swift, Kotlin, and TypeScript runtimes sample identical values.

| | Lanes | Lottie | Rive | Motion for React | SwiftUI or Compose animation |
| --- | --- | --- | --- | --- | --- |
| Animates | Your native views and DOM elements | Its own vector renderer | Its own vector renderer | DOM elements | Native views |
| Platforms from one definition | iOS, Android, web | iOS, Android, web | iOS, Android, web | Web | One platform each |
| Seek and reverse | Yes, on every platform | Yes | Through its state machine | Yes | Limited, and the API differs by platform |
| Reduced-motion variant | In the file | Up to the host app | Up to the host app | Up to the host app | Up to the host app |
| Authoring | A code DSL on every platform or JSON. Lanes Studio and its Figma importer are in progress. | After Effects | Rive editor | Code | Code |

Lanes does not render vector artwork, play state machines, or animate layout and size. It animates translation, rotation, scale, opacity, and background color on views you provide.

## Quick start

The **Arrival** demo plays [one timeline file](shared/arrival.lanes.json) on each platform. It lifts and tilts a boarding pass, then springs its badge, title, details, and replay button into place. The same file defines an opacity-only sequence for Reduce Motion.

| Platform | Run Arrival | Use the library |
| --- | --- | --- |
| iOS | Open [LanesDemo.xcodeproj](ios/Demo/LanesDemo.xcodeproj) in Xcode 16+, run the **LanesDemo** scheme, and select **Arrival**. | [iOS](ios/README.md) |
| Android | Open [android](android) in Android Studio and run the **demo** module. | [Android](android/README.md) |
| React | In [react](react), run `npm ci` and `npm run dev`. | [React](react/README.md) |
| Studio (work in progress) | In [studio](studio), run `npm ci` and `npm run dev`. Arrival opens in the editor. | [Lanes Studio](studio/README.md) |

Each demo provides play, pause, backward playback, and a slider that seeks in seconds. The runtimes use seconds, radians, and logical display units. Layout, fonts, and accessibility settings come from the host app.

A timeline is a tree of serial, parallel, and staggered groups. Each **lane** runs a sequence of motions on one target, and each **motion** animates several properties together with one duration and easing.

```swift
import Lanes

Timeline(playback: .serial) {
    Lane(target: Part.icon) {
        Motion(easing: .easeOut, duration: 0.16).translateY(to: -18).scale(to: 1.1)
        Motion(easing: .spring(dampingRatio: 0.68, stiffness: 220), duration: 0.36).translateY(to: 0).scale(to: 1)
    }
    Timeline(playback: .stagger(delay: 0.08)) {
        Lane(target: Part.title) { Motion().translateY(from: 16).opacity(from: 0) }
        Lane(target: Part.detail) { Motion().translateY(from: 16).opacity(from: 0) }
    }
}
```

The same timeline in Kotlin and TypeScript. Wrap the outermost timeline in `LanesDocument(...)` to play it with `document.timeline()`, `rememberTimeline`, or `useLanes`.

```kotlin
import io.github.seu0313.lanes.*

Timeline(
    Lane(
        target = "icon",
        motions = listOf(
            Motion(MotionEasing.EaseOut, 0.16).translateY(to = -18).scale(to = 1.1),
            Motion(MotionEasing.Spring(0.68, 220.0), 0.36).translateY(to = 0).scale(to = 1),
        ),
    ),
    Timeline(
        TimelinePlayback.Stagger(0.08),
        Lane(target = "title", motions = listOf(Motion().translateY(from = 16, to = 0).opacity(from = 0, to = 1))),
        Lane(target = "detail", motions = listOf(Motion().translateY(from = 16, to = 0).opacity(from = 0, to = 1))),
    ),
)
```

```ts
import { Lane, MotionEasing, Timeline, TimelinePlayback } from '@lanes/react';

Timeline({
  children: [
    Lane({
      target: 'icon',
      motions: [{
        easing: MotionEasing.easeOut,
        duration: 0.16,
        translateY: { to: -18 },
        scale: { to: 1.1 },
      }, {
        easing: MotionEasing.spring(0.68, 220),
        duration: 0.36,
        translateY: { to: 0 },
        scale: { to: 1 },
      }],
    }),
    Timeline({
      playback: TimelinePlayback.stagger(0.08),
      children: ['title', 'detail'].map(target => Lane({
        target,
        motions: [{ translateY: { from: 16, to: 0 }, opacity: { from: 0, to: 1 } }],
      })),
    }),
  ],
});
```

Every platform repeats a lane with `playCount`. Swift can also omit `to` to animate back to the view's current value. Lanes JSON requires `to`, so the Kotlin and TypeScript DSLs, which produce Lanes JSON, require it too.

## Repository

| Directory | Contents |
| --- | --- |
| [ios](ios) | Swift package sources, the XCTest suite, and the LanesDemo app. [Package.swift](Package.swift) stays at the root so Swift Package Manager can resolve the package. |
| [android](android) | Kotlin core for the JVM, the Android View and Jetpack Compose adapters, and the native demo. |
| [react](react) | TypeScript core, the `useLanes` hook, and the web demo. |
| [studio](studio) | Lanes Studio, the browser editor and Figma importer. Work in progress. It uses the TypeScript core from `react/src`. |
| [shared](shared) | The Lanes JSON v1 contract, the Arrival timeline, and the parity fixture. |
| [docs](docs) | [Architecture](docs/ARCHITECTURE.md) and design decisions. |

## Tests

Continuous integration runs every suite on each push. To run them locally:

| Suite | Command |
| --- | --- |
| Swift core on Linux or macOS | `swift test` |
| iOS adapters on a Simulator | `xcodebuild test -scheme Lanes -destination 'platform=iOS Simulator,name=iPhone 16'` |
| Android | `cd android && ./gradlew :lanes-core:test :lanes-view:assembleDebug :lanes-compose:testDebugUnitTest :lanes-compose:assembleDebug :demo:assembleDebug` |
| React | `cd react && npm ci && npm test` |
| Studio | `cd studio && npm ci && npm run typecheck && npm test` |
| Studio exports on every runtime | `cd studio && npm run test:parity` (requires Swift 6 and JDK 17) |

## License

[MIT](LICENSE)
