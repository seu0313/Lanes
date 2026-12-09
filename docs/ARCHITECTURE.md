# Lanes architecture

Lanes has one timing model and three implementations of it: Swift, Kotlin, and TypeScript. Each platform adds a thin adapter that applies sampled values to its own views. Lanes Studio authors the shared JSON format and runs on the TypeScript core. This document explains where each responsibility lives and why.

## Layers

```mermaid
flowchart TB
    subgraph contract[shared/]
        json[Lanes JSON v1]
        fixture[parity fixture and expected samples]
    end
    subgraph cores[Cores · no UI dependencies]
        swiftCore[Swift · ios/Sources/Lanes]
        kotlinCore[Kotlin · android/lanes-core]
        tsCore[TypeScript · react/src/core.ts]
    end
    subgraph adapters[Adapters]
        uikit[UIKit]
        swiftui[SwiftUI]
        view[Android View]
        compose[Jetpack Compose]
        dom[DOM and React hook]
    end
    json --> swiftCore & kotlinCore & tsCore
    fixture -.verifies.-> swiftCore & kotlinCore & tsCore
    swiftCore --> uikit & swiftui
    kotlinCore --> view & compose
    tsCore --> dom
    tsCore --> studio[Lanes Studio]
```

- **Cores** validate a document, compile it into a schedule, and sample that schedule at any time. They have no UI dependencies. The Swift core builds and tests on Linux, the Kotlin core runs on the plain JVM, and the TypeScript core runs in Node.
- **Adapters** capture starting values from real views, drive a frame clock, and write sampled values back. They own rendering details: `CATransform3D` and SwiftUI modifiers on iOS, `View.animationMatrix` and a draw-phase `Modifier.Node` on Android, and CSS `matrix3d` on the web.
- **Lanes Studio** imports the TypeScript core directly from `react/src`, so the editor previews exactly what the web runtime plays. Timing or projection changes belong in the cores, never in Studio.

## Timing model

Timelines come from JSON or from a code DSL. The Swift result builder compiles directly to a schedule. The Kotlin and TypeScript builders produce the same tree as a loaded Lanes JSON document, and tests check that Arrival declared in code samples exactly like the shared file.

A document is a tree. A **lane** runs **steps** in order on one target, and each step animates several properties together with one duration and easing. Groups place their children in time:

| Group | Child start | Group end |
| --- | --- | --- |
| `serial` | The previous child's end | The last child's end |
| `parallel` | The group's start | The latest child end |
| `stagger` | The group's start plus `index × delay` | The latest child end |

Compilation flattens the tree into **channels**, one per target and property, each holding a sorted list of segments with a start, an end, an easing curve, and endpoints. Uniform `scale` expands into `scaleX`, `scaleY`, and `scaleZ` before anything else, so a uniform scale and a single-axis scale on the same target collide as expected.

### Half-open intervals

Each segment covers `[start, end)`. Two writes to the same channel may touch, with one ending exactly where the next begins, but may not overlap. Compilation rejects overlaps instead of choosing a winner, so a timeline never depends on evaluation order. Touching segments are the common case. A lift followed by a settle on the same property is two adjacent segments.

### Inherited endpoints

`from` is optional. An omitted `from` resolves to the previous segment's `to` on that channel, or to the baseline captured from the view on first use. Resolution happens once per baseline capture (`resolve` in TypeScript), so sampling stays a pure function of time. This is what lets a designer write "fade in" as `opacity: { from: 0 }` without knowing the view's resting opacity.

### Sampling

Sampling a channel is a binary search for the last segment that starts at or before `t`, followed by an eased interpolation within it. Before its first segment, a channel holds its baseline, and after a segment ends it holds that segment's `to`. Because sampling is stateless, seeking, forward playback, and backward playback all read the same function. Reversing playback just walks `t` the other way.

### Repeating lanes

A lane can repeat with `playCount`, in the DSLs and in JSON. The compiler stores one cycle and maps time into it, so a long repeat costs no extra memory. Each iteration restarts from the values before the lane, and an exact iteration boundary samples as the start of the next iteration. The lane reserves its channels until its final iteration ends, so other lanes cannot write those properties mid-repeat. The parity fixture includes a repeating lane whose samples land on iteration boundaries. To repeat a whole timeline, including forever, use the playback options instead.

## Easing

The named curves and `cubicBezier` are standard CSS cubic Béziers, solved for `x` by bisection to full double precision, so every runtime lands on the same `y`.

`spring` is defined as a **duration-bound easing**, not a physics simulation that settles on its own schedule. It takes a damping ratio and stiffness for unit mass and zero initial velocity, evaluates the closed-form response at `sqrt(stiffness) × duration × progress`, and always reaches its exact endpoint at the step's declared duration. This keeps durations authoritative, which serial and staggered groups need to stay predictable, and it gives every runtime the same formula instead of three integrators. The underdamped and overdamped branches are written to stay numerically stable near critical damping.

Spring progress may overshoot for transforms. For opacity and color, progress is clamped to the endpoint range so a spring never produces an invalid value.

## Color

Background colors are stored as sRGB components with linear alpha. Interpolation happens in **premultiplied linear sRGB**. Each runtime decodes the sRGB transfer function, weights each color by its alpha, mixes, and re-encodes. Fading from transparent to a solid color therefore does not pass through a dark fringe, and the three runtimes agree to within floating-point rounding.

## Projection

Every adapter renders transforms with the same planar projection centered on the view. It rotates about X, then Y, then Z, scales, translates, and applies a perspective with a depth of 800 logical units. Logical units are points on iOS, dp on Android, and CSS pixels on the web. Each core computes the matrix (`projectMotion` in TypeScript, `MotionProjection` in Kotlin, and `MotionGeometry.swift` in Swift), and adapters only convert it to their native transform type. If any corner of the view would project behind the viewer, the frame is reported as not visible and the adapter hides the view instead of drawing a flipped image.

## Playback lifecycle

Adapters share the same lifecycle rules:

1. **Baselines are captured once** when a run is prepared, and only for the channels the timeline animates. Later frames never re-read the view.
2. **Runs are tied to their registrations.** A run remembers the exact view registrations it captured at the start. If a view is replaced mid-run, for example after a SwiftUI identity change or a React remount, the new view does not receive frames from the old run.
3. **Stopping leaves the last frame.** Pause, cancellation, and target loss all keep the last applied frame on screen. Completion runs after the clock stops, and reports `finished`, `cancelled`, or `targetLost`.
4. **Direct playback keeps its baselines** after it finishes, so the same timeline can be sought or played backward from the end without re-capturing.
5. **UI mutation happens on the main thread.** Swift enforces this with `@MainActor`, and the Android adapters check the main looper at each entry point.

## Determinism and testing

The cores accept an injected clock (`MotionClock`), so playback tests drive frames explicitly instead of waiting on a display link, a Choreographer, or `requestAnimationFrame`. Seeks, frame boundaries, direction changes, and completion ordering are all tested without real time.

Cross-platform agreement is tested in two places:

- **The parity fixture** (`shared/parity.lanes.json` and `shared/parity.expected.json`) covers timing, inherited endpoints, every easing, color interpolation, and reduced-motion selection. The Swift, Kotlin, and TypeScript suites each sample it and compare against the same expected values.
- **Studio export parity** (`npm run test:parity` in `studio/`) generates documents the way the editor does, including a Figma-style transition, then compiles a small Swift sampler and runs a JVM sampler against the repository's own runtimes. It checks the standard and reduced-motion branches at the start, midpoint, and end.

On iOS, an additional test renders the same timeline through UIKit and SwiftUI and checks that both adapters produce the same projected geometry.

## Lanes Studio

Studio keeps its own scene and project formats (`.lanes-project.json`, `.lanes-scene.json`) and exports plain Lanes JSON, so apps never depend on editor metadata.

To **generate a transition from two poses**, Studio pairs layers in the start and end frames by ID or by name, and lets the author resolve ambiguous or unmatched layers. For each pair it emits translation of the layer's center, the shortest rotation, per-axis scale, opacity, and background color. It refuses changes that the runtime cannot reproduce faithfully. That includes different content or artwork, a corner radius that would not scale with the box, and a non-uniform resize combined with rotation. Refused changes are listed for the author to exclude or edit by hand instead of producing an animation that drifts from the design.

The Figma importer captures selected frames locally inside Figma. It edits only temporary copies for previews and cleans them up, and it exports a scene file that Studio opens.
