# Lanes for Android

`lanes-core` loads, validates, compiles, and samples portable Lanes JSON v1 on the JVM. `lanes-view` adds a main-thread Android View player backed by `Choreographer` on API 29 and later. `lanes-compose` plays the same timelines on Jetpack Compose layouts. The native demo packages the repository's shared [arrival timeline](../shared/arrival.lanes.json) as an asset during the build.

## Build and run

Use JDK 17 from this directory. The Android library and demo also need Android SDK Platform 35 with the SDK location set in `ANDROID_HOME` or `local.properties`.

```sh
./gradlew :lanes-core:test :lanes-compose:testDebugUnitTest
./gradlew :lanes-view:assembleDebug :lanes-compose:assembleDebug :demo:assembleDebug
adb install -r demo/build/outputs/apk/debug/demo-debug.apk
adb shell am start -n io.github.seu0313.lanes.demo/.ArrivalActivity
```

The demo opens the View version of Arrival. Its playback panel draws a lane chart with one row per target and a bar for each step, synchronized with playback and the scrubber. Its **Open Compose version** button shows the same timeline on Compose layouts.

<p align="center"><img src="../docs/media/android-demo.gif" width="320" alt="The Android View demo playing Arrival forward and backward with its lane chart"></p>

## Use the library in another project

With a local checkout beside your Android project, include the modules you need in your project's `settings.gradle.kts` and point Gradle to them.

```kotlin
include(":lanes-core", ":lanes-view", ":lanes-compose")
project(":lanes-core").projectDir = file("../lanes/android/lanes-core")
project(":lanes-view").projectDir = file("../lanes/android/lanes-view")
project(":lanes-compose").projectDir = file("../lanes/android/lanes-compose")
```

Make the Android library and Kotlin plugins available in the root Gradle build, following the [demo's plugin configuration](build.gradle). Add `implementation(project(":lanes-view"))` or `implementation(project(":lanes-compose"))` to the app's dependencies. The Compose module also needs the Compose compiler plugin and `android.useAndroidX=true`. For a JVM-only consumer, include and depend on `lanes-core` alone.

## Declare a timeline in Kotlin

`Timeline`, `Lane`, and `Motion` mirror the Swift DSL. A `Motion` takes its easing and duration in seconds, and each chained property returns a new motion. `Lane` plays its motions in order and repeats them `playCount` times. `Timeline` places its children with `TimelinePlayback.Serial`, `Parallel`, or `Stagger(delay)` and defaults to serial. Wrap the outermost timeline in `LanesDocument` to play it.

```kotlin
import io.github.seu0313.lanes.*

val texts = listOf("title", "detail", "action")

val arrival = LanesDocument(
    timeline = Timeline(
        playback = TimelinePlayback.Parallel,
        Lane(
            target = "card",
            motions = listOf(
                Motion(MotionEasing.EaseOut, 0.18).translateY(from = 46, to = -12).opacity(from = 0, to = 1),
                Motion(MotionEasing.Spring(dampingRatio = 0.68, stiffness = 160.0), 0.49).translateY(to = 0),
            ),
        ),
        Timeline(
            TimelinePlayback.Stagger(0.1),
            texts.map { id ->
                Lane(target = id, motions = listOf(Motion(duration = 0.51).translateY(from = 29, to = 0).opacity(from = 0, to = 1)))
            },
        ),
        Lane(
            target = "badge",
            playCount = 2,
            motions = listOf(
                Motion(MotionEasing.EaseOut, 0.2).translateY(to = -6),
                Motion(MotionEasing.EaseIn, 0.2).translateY(to = 0),
            ),
        ),
    ),
    reducedMotion = Timeline(
        TimelinePlayback.Parallel,
        (listOf("card", "badge") + texts).map { id -> Lane(target = id, motions = listOf(Motion(duration = 0.2).opacity(from = 0, to = 1))) },
    ),
)

val playback = arrival.timeline() // Views. In a composable, use rememberTimeline(arrival).
```

`Motion()` defaults to 0.3 seconds with `EaseInOut`, like the Swift initializer. A motion without properties holds for its duration. An omitted `from` starts from the value at that moment. `to` is required because Lanes JSON requires it. Values accept any `Number`. `LanesDocument(...)` validates both branches and throws `MotionException` for the same problems as a loaded document, such as overlapping writes to one property.

## Sample on the JVM

```kotlin
import io.github.seu0313.lanes.MotionChannel
import io.github.seu0313.lanes.LanesDocument
import io.github.seu0313.lanes.MotionValue

val document = LanesDocument.load(json)
val schedule = document.compile(reducedMotion = false)
val sampler = schedule.resolve(
    baselines = mapOf("card" to mapOf(MotionChannel.Opacity to MotionValue.Scalar(0.4))),
)
val frame = sampler.sample(schedule.duration / 2)
```

`schedule.intervals` lists when each step writes which properties, grouped by target, for drawing a timeline. `ViewTimeline` and `ComposeTimeline` expose the same list as `intervals`.

Frames contain the animated channels only. Baseline channels omitted from the input start at their identity value. The loader validates both the standard and reduced-motion branches.

## Play on Android

Create a timeline from the shared document and bind the views before playing it. The Arrival demo includes a scrubber and direction controls.

```kotlin
import io.github.seu0313.lanes.view.timeline

val timeline = document.timeline()
timeline.bind("card", card)
timeline.bind("badge", badge)
timeline.bind("title", title)
timeline.bind("detail", detail)
timeline.bind("action", action)

timeline.play()
timeline.pause()
timeline.seek(0.25)
timeline.backward.play()
```

Use `currentTime`, `duration`, and `isPlaying` to display controls. Seeking applies the sampled frame immediately and clamps to the timeline. Direction changes and replays reuse the captured starting values. A forward play at the end restarts at zero. A backward play at zero starts at the end. The timeline selects the reduced-motion branch when created, with an explicit `reducedMotion` override.

## Play with Jetpack Compose

Remember a timeline in the composable that owns the targets, and mark each target with `Modifier.laneTarget`. Start playback from an effect so the targets are attached first.

```kotlin
import io.github.seu0313.lanes.compose.laneTarget
import io.github.seu0313.lanes.compose.rememberTimeline

@Composable
fun Arrival(document: LanesDocument) {
    val timeline = rememberTimeline(document)
    LaunchedEffect(timeline) {
        withFrameNanos { }
        timeline.forward.play()
    }

    Column {
        Card(Modifier.laneTarget("card", timeline))
        Text("Arrival confirmed", Modifier.laneTarget("title", timeline))
        Slider(
            value = (timeline.currentTime / timeline.duration).toFloat(),
            onValueChange = { timeline.seek(timeline.duration * it) },
        )
    }
}
```

The Compose timeline has the same `play`, `pause`, `seek`, `cancel`, `forward`, and `backward` API as the View timeline. `currentTime` and `isPlaying` are snapshot state, so reading them recomposes only the code that displays them. Frames never recompose or relayout the targets. The modifier transforms, fades, and fills its content in the draw phase, so put it before `clip`, `background`, and `border` to animate them too. Layout and hit testing keep the untransformed bounds.

Compose has no readable resting opacity or transform, so the first run starts each target from its identity values, and later runs start from the last applied frame. To animate `backgroundColor`, pass the resting color as `laneTarget(id, timeline, background = color)` instead of `Modifier.background`. Leaving the composition ends an active run with `TargetLost`. A node that replaces a target mid-run, for example after a `key` change, receives frames only from later runs. `rememberTimeline` selects the reduced-motion branch when Android reports that animators are disabled, and cancels the timeline when it leaves the composition.

## Low-level view player

```kotlin
import io.github.seu0313.lanes.LanesDocument
import io.github.seu0313.lanes.MotionRepeat
import io.github.seu0313.lanes.view.ViewMotionPlayer

val document = context.assets.open("arrival.lanes.json").bufferedReader().use { LanesDocument.load(it) }
val player = ViewMotionPlayer()
player.bind("card", card)
player.bind("badge", badge)
player.bind("title", title)
player.bind("detail", detail)
player.bind("action", action)

// Call on the main thread with all affected views attached and laid out.
player.play(document, repeating = MotionRepeat.Once) { outcome ->
    // Finished, Cancelled, or TargetLost
}
```

The player selects the reduced-motion branch when Android reports that animators are disabled. Pass `reducedMotion` explicitly to override that choice. The player captures a baseline for each affected view when play starts. Call `cancel()` to stop at the current frame or `unbind(id)` to remove a registration. Detaching or unbinding an active target ends the run with `TargetLost`. A finite run applies its exact last sample before it reports `Finished`.

The adapter renders the transform in the View's animation matrix using dp and radians. Use a hardware-accelerated View for projection and an outer wrapper when ordinary Android transforms or hit testing need to move independently. Android's animation matrix acts on the rendered view while touch bounds can follow the layout. [Android View API](https://developer.android.com/reference/android/view/View#setAnimationMatrix(android.graphics.Matrix))

Opacity starts at the View's current alpha. Animated backgrounds accept an empty background, a `ColorDrawable`, or a solid-color `GradientDrawable`. Applying background color sets a uniform 8-bit ARGB color and retains a solid `GradientDrawable`'s shape.
