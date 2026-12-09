package io.github.seu0313.lanes.view

import android.animation.ValueAnimator
import android.view.View
import io.github.seu0313.lanes.MotionDirection
import io.github.seu0313.lanes.LanesDocument
import io.github.seu0313.lanes.MotionException
import io.github.seu0313.lanes.MotionInterval
import io.github.seu0313.lanes.MotionOutcome
import io.github.seu0313.lanes.MotionSchedule

/** Binds a document to Android views and owns its playback position. Use on the main thread. */
fun LanesDocument.timeline(reducedMotion: Boolean = !ValueAnimator.areAnimatorsEnabled()): ViewTimeline =
    ViewTimeline(compile(reducedMotion))

class ViewTimeline private constructor(
    private val state: State,
    private val direction: MotionDirection,
) {
    internal constructor(schedule: MotionSchedule) : this(State(schedule), MotionDirection.Forward)

    val isPlaying: Boolean get() = state.player.isRunning
    val currentTime: Double get() = state.player.currentTime
    val duration: Double get() = state.schedule.duration

    /** Step intervals of the selected branch, for drawing the timeline. */
    val intervals: List<MotionInterval> get() = state.schedule.intervals

    val forward: ViewTimeline get() = ViewTimeline(state, MotionDirection.Forward)
    val backward: ViewTimeline get() = ViewTimeline(state, MotionDirection.Backward)

    fun bind(id: String, view: View) = state.player.bind(id, view)
    fun unbind(id: String) = state.player.unbind(id)

    /** Starts or resumes in this instance's direction. */
    fun play(completion: ((MotionOutcome) -> Unit)? = null) {
        prepare()
        if (!state.player.isPrepared) {
            completion?.invoke(MotionOutcome.Finished)
            return
        }
        if (completion != null) state.completion = completion
        state.player.resume(direction)
    }

    fun pause() = state.player.pause()

    /** Applies the frame at [seconds], clamped to the timeline duration. */
    fun seek(seconds: Double) {
        if (!seconds.isFinite()) throw MotionException("Motion seek time must be finite")
        prepare()
        state.player.seek(seconds)
    }

    fun cancel() {
        state.player.cancel()
        if (!state.player.isPrepared) state.completion = null
    }

    private fun prepare() {
        if (state.player.isPrepared) return
        state.player.prepare(state.schedule) { outcome ->
            val completion = state.completion
            state.completion = null
            completion?.invoke(outcome)
        }
    }

    private class State(val schedule: MotionSchedule) {
        val player = ViewMotionPlayer()
        var completion: ((MotionOutcome) -> Unit)? = null
    }
}
