package io.github.seu0313.lanes.compose

import android.animation.ValueAnimator
import android.os.Looper
import android.view.Choreographer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import io.github.seu0313.lanes.MotionClock
import io.github.seu0313.lanes.MotionDirection
import io.github.seu0313.lanes.LanesDocument
import io.github.seu0313.lanes.MotionException
import io.github.seu0313.lanes.MotionInterval
import io.github.seu0313.lanes.MotionOutcome
import io.github.seu0313.lanes.MotionPlayback
import io.github.seu0313.lanes.MotionRepeat
import io.github.seu0313.lanes.MotionSchedule

/**
 * Remembers a timeline for [document] and cancels it silently when it leaves the composition.
 * Attach targets with [androidx.compose.ui.Modifier.laneTarget], then play after they appear.
 */
@Composable
fun rememberTimeline(
    document: LanesDocument,
    reducedMotion: Boolean = !ValueAnimator.areAnimatorsEnabled(),
): ComposeTimeline {
    val timeline = remember(document, reducedMotion) { ComposeTimeline(document.compile(reducedMotion)) }
    DisposableEffect(timeline) { onDispose { timeline.dispose() } }
    return timeline
}

/**
 * Binds a compiled schedule to Compose targets and owns its playback position. Copies made with
 * [forward] and [backward] share targets and position. Use on the main thread.
 */
@Stable
class ComposeTimeline private constructor(
    internal val state: State,
    private val direction: MotionDirection,
) {
    internal constructor(
        schedule: MotionSchedule,
        clock: MotionClock = ChoreographerClock(),
        checkThread: () -> Unit = ::checkMainThread,
    ) : this(State(schedule, clock, checkThread), MotionDirection.Forward)

    /** True while frames are advancing. Reading it in composition subscribes to changes. */
    val isPlaying: Boolean get() = state.playing.value

    /** The playhead in seconds. Reading it in composition recomposes on every frame. */
    val currentTime: Double get() = state.time.doubleValue

    val duration: Double get() = state.schedule.duration

    /** Step intervals of the selected branch, for drawing the timeline. */
    val intervals: List<MotionInterval> get() = state.schedule.intervals

    val forward: ComposeTimeline get() = ComposeTimeline(state, MotionDirection.Forward)
    val backward: ComposeTimeline get() = ComposeTimeline(state, MotionDirection.Backward)

    /** Starts or resumes in this instance's direction. Every animated target must be attached. */
    fun play(completion: ((MotionOutcome) -> Unit)? = null) {
        state.checkThread()
        state.prepare()
        if (!state.playback.isPrepared) {
            completion?.invoke(MotionOutcome.Finished)
            return
        }
        if (completion != null) state.completion = completion
        state.playback.resume(direction)
        state.sync()
    }

    /** Holds the last applied frame. */
    fun pause() {
        state.checkThread()
        state.playback.pause()
        state.sync()
    }

    /** Applies the frame at [seconds], clamped to the timeline, and keeps playing or paused. */
    fun seek(seconds: Double) {
        state.checkThread()
        if (!seconds.isFinite()) throw MotionException("Motion seek time must be finite")
        state.prepare()
        state.playback.seek(seconds)
        state.sync()
    }

    /** Stops playback, leaves the last frame, and reports [MotionOutcome.Cancelled]. */
    fun cancel() {
        state.checkThread()
        state.cancel()
    }

    internal fun dispose() {
        state.completion = null
        state.cancel()
    }

    override fun equals(other: Any?): Boolean =
        other is ComposeTimeline && other.state === state && other.direction == direction

    override fun hashCode(): Int = 31 * System.identityHashCode(state) + direction.hashCode()

    internal class State(
        val schedule: MotionSchedule,
        clock: MotionClock,
        val checkThread: () -> Unit,
    ) {
        val playback = MotionPlayback(clock)
        val time = mutableDoubleStateOf(0.0)
        val playing = mutableStateOf(false)
        var completion: ((MotionOutcome) -> Unit)? = null

        private val registrations = mutableMapOf<String, LaneTargetState>()
        private var activeTargets: Map<String, LaneTargetState>? = null

        fun register(id: String, target: LaneTargetState) {
            checkThread()
            require(id.isNotEmpty()) { "Target ID must be nonempty" }
            val previous = registrations.put(id, target)
            if (previous != null && previous !== target && activeTargets?.get(id) === previous) targetLost()
        }

        fun unregister(id: String, target: LaneTargetState) {
            checkThread()
            if (registrations[id] === target) registrations.remove(id)
            if (activeTargets?.get(id) === target) targetLost()
        }

        fun prepare() {
            if (playback.isPrepared) return
            // The run keeps the registrations it captured, so a replacement target never
            // receives frames from it.
            val targets = mutableMapOf<String, LaneTargetState>()
            fun available(id: String): LaneTargetState? =
                targets[id]?.takeIf { registrations[id] === it && it.isAttached }

            try {
                playback.prepare(
                    schedule,
                    MotionRepeat.Once,
                    { id, channels ->
                        registrations[id]?.takeIf { it.isAttached }?.let { target ->
                            targets[id] = target
                            target.captureBaseline(channels)
                        }
                    },
                    { available(it) != null },
                    apply@{ frame ->
                        val resolved = frame.keys.associateWith { id ->
                            available(id) ?: run {
                                targetLost()
                                return@apply
                            }
                        }
                        activeTargets = targets
                        for ((id, pose) in frame) {
                            if (activeTargets !== targets) break
                            resolved.getValue(id).apply(pose)
                        }
                        time.doubleValue = playback.currentTime
                    },
                    { outcome ->
                        if (activeTargets === targets && outcome != MotionOutcome.Finished) activeTargets = null
                        sync()
                        val callback = completion
                        completion = null
                        callback?.invoke(outcome)
                    },
                )
            } catch (error: Exception) {
                if (activeTargets === targets) activeTargets = null
                throw error
            }
        }

        fun cancel() {
            playback.cancel()
            if (!playback.isPrepared) {
                activeTargets = null
                completion = null
            }
            sync()
        }

        fun sync() {
            time.doubleValue = playback.currentTime
            playing.value = playback.isRunning
        }

        private fun targetLost() {
            playback.targetLost()
            if (!playback.isPrepared) activeTargets = null
            sync()
        }
    }
}

internal class ChoreographerClock : MotionClock {
    private val choreographer = Choreographer.getInstance()
    private var callback: Choreographer.FrameCallback? = null

    override val now: Double get() = System.nanoTime() * 1e-9

    override fun start(tick: (Double) -> Unit) {
        val next = object : Choreographer.FrameCallback {
            override fun doFrame(frameTimeNanos: Long) {
                if (callback !== this) return
                tick(frameTimeNanos * 1e-9)
                if (callback === this) choreographer.postFrameCallback(this)
            }
        }
        callback = next
        choreographer.postFrameCallback(next)
    }

    override fun stop() {
        callback?.let(choreographer::removeFrameCallback)
        callback = null
    }
}

private fun checkMainThread() {
    check(Looper.myLooper() === Looper.getMainLooper()) { "ComposeTimeline requires the main thread" }
}
