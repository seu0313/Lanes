# Motion for Android

`motion-core` loads, validates, compiles, and samples portable Motion v1 JSON on the JVM. `motion-view` adds a main-thread Android View player backed by `Choreographer` on API 29 and later. The native demo packages the repository's shared [arrival timeline](../shared/arrival.motion.json) as an asset during the build.

## Build and run

Use JDK 17 from this directory. The Android library and demo also need Android SDK Platform 35 with the SDK location set in `ANDROID_HOME` or `local.properties`.

```sh
./gradlew :motion-core:test
./gradlew :motion-view:assembleDebug :demo:assembleDebug
adb install -r demo/build/outputs/apk/debug/demo-debug.apk
adb shell am start -n motion.demo/.ArrivalActivity
```

## Use the library in another project

With a local checkout beside your Android project, include both modules in your project's `settings.gradle.kts` and point Gradle to them.

```kotlin
include(":motion-core", ":motion-view")
project(":motion-core").projectDir = file("../project-c/android/motion-core")
project(":motion-view").projectDir = file("../project-c/android/motion-view")
```

Make the Android library and Kotlin plugins available in the root Gradle build, following the [demo's plugin configuration](build.gradle). Add `implementation(project(":motion-view"))` to the app's dependencies. For a JVM-only consumer, include and depend on `motion-core` alone.

## Sample on the JVM

```kotlin
import motion.MotionChannel
import motion.MotionDocument
import motion.MotionValue

val document = MotionDocument.load(json)
val schedule = document.compile(reducedMotion = false)
val sampler = schedule.resolve(
    baselines = mapOf("card" to mapOf(MotionChannel.Opacity to MotionValue.Scalar(0.4))),
)
val frame = sampler.sample(schedule.duration / 2)
```

Frames contain the animated channels only. Baseline channels omitted from the input start at their identity value. The loader validates both the standard and reduced-motion branches.

## Play on Android

Create a timeline from the shared document and bind the views before playing it. The Arrival demo includes a scrubber and direction controls.

```kotlin
import motion.android.timeline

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

## Low-level view player

```kotlin
import motion.MotionDocument
import motion.MotionRepeat
import motion.android.ViewMotionPlayer

val document = context.assets.open("arrival.motion.json").bufferedReader().use { MotionDocument.load(it) }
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
