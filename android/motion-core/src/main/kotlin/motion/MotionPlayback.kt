package motion

sealed interface MotionRepeat {
    data object Once : MotionRepeat
    /** Total iterations, including the first. */
    data class Count(val iterations: Int) : MotionRepeat
    data object Forever : MotionRepeat
}

enum class MotionOutcome { Finished, Cancelled, TargetLost }

/** Supplies monotonic time in seconds. Ticks and playback calls run on the same thread. */
interface MotionClock {
    val now: Double
    fun start(tick: (Double) -> Unit)
    fun stop()
}

/** Plays compiled schedules without depending on a UI toolkit. Use from one thread. */
class MotionPlayback(private val clock: MotionClock) {
    private var run: Run? = null
    private var preparing = false
    private var stopping = false

    val isRunning: Boolean get() = run != null

    /** Captures one baseline per affected target before applying any frame. */
    fun play(
        schedule: MotionSchedule,
        repeating: MotionRepeat = MotionRepeat.Once,
        captureBaseline: (String, Set<MotionChannel>) -> MotionPose?,
        isTargetAvailable: (String) -> Boolean,
        applyFrame: (MotionFrame) -> Unit,
        completion: (MotionOutcome) -> Unit = {},
    ) {
        if (run != null || preparing || stopping) throw MotionException("Motion playback is busy")
        val next = try {
            preparing = true
            val totalDuration = totalDuration(schedule.duration, repeating)
            if (schedule.targetChannels.isEmpty()) {
                null
            } else {
                val baselines = schedule.targetChannels.mapValues { (id, channels) ->
                    captureBaseline(id, channels) ?: throw MotionException("Missing target '$id'")
                }
                val sampler = schedule.resolve(baselines)
                for (id in schedule.targetChannels.keys) {
                    if (!isTargetAvailable(id)) throw MotionException("Missing target '$id'")
                }
                val start = clock.now
                if (!start.isFinite()) throw MotionException("Invalid clock time")
                Run(start, schedule.duration, totalDuration, schedule.targetChannels.keys, sampler,
                    isTargetAvailable, applyFrame, completion)
            }
        } finally {
            preparing = false
        }

        if (next == null) {
            completion(MotionOutcome.Finished)
            return
        }

        run = next
        try {
            next.applyFrame(next.sampler.sample(0.0))
            if (run !== next) return
            next.clockStarted = true
            clock.start { time -> tick(time, next) }
        } catch (error: Exception) {
            clear(next)
            throw error
        }
    }

    /** Leaves the last applied frame in place. */
    fun cancel() {
        run?.let { finish(it, MotionOutcome.Cancelled) }
    }

    /** Ends a run when the renderer detects that a captured target disappeared. */
    fun targetLost() {
        run?.let { finish(it, MotionOutcome.TargetLost) }
    }

    private fun tick(time: Double, next: Run) {
        if (run !== next || next.ticking || !time.isFinite()) return
        next.ticking = true
        try {
            for (id in next.targetIds) {
                val available = next.isTargetAvailable(id)
                if (run !== next) return
                if (!available) {
                    finish(next, MotionOutcome.TargetLost)
                    return
                }
            }
            val elapsed = (time - next.start).coerceIn(next.lastElapsed, Double.MAX_VALUE)
            next.lastElapsed = elapsed
            val finished = next.totalDuration?.let { elapsed >= it } ?: false
            val localTime = if (finished) next.duration else iterationTime(elapsed, next.duration)
            next.applyFrame(next.sampler.sample(localTime))
            if (finished) finish(next, MotionOutcome.Finished)
        } catch (error: Exception) {
            clear(next)
            throw error
        } finally {
            next.ticking = false
        }
    }

    private fun iterationTime(elapsed: Double, duration: Double): Double {
        if (elapsed < duration) return elapsed
        val nearest = Math.rint(elapsed / duration)
        if (nearest < 4_503_599_627_370_496.0 && nearest * duration == elapsed) return 0.0
        return elapsed % duration
    }

    private fun finish(next: Run, outcome: MotionOutcome) {
        if (clear(next)) next.completion(outcome)
    }

    private fun clear(next: Run): Boolean {
        if (run !== next) return false
        run = null
        if (next.clockStarted) {
            stopping = true
            try {
                clock.stop()
            } finally {
                stopping = false
            }
        }
        return true
    }

    private fun totalDuration(duration: Double, repeating: MotionRepeat): Double? = when (repeating) {
        MotionRepeat.Once -> duration
        MotionRepeat.Forever -> null
        is MotionRepeat.Count -> {
            if (repeating.iterations <= 0) throw MotionException("Repeat count must be positive")
            val total = duration * repeating.iterations
            if (!total.isFinite()) throw MotionException("Timeline timing overflow")
            total
        }
    }

    private class Run(
        val start: Double,
        val duration: Double,
        val totalDuration: Double?,
        val targetIds: Set<String>,
        val sampler: MotionSampler,
        val isTargetAvailable: (String) -> Boolean,
        val applyFrame: (MotionFrame) -> Unit,
        val completion: (MotionOutcome) -> Unit,
    ) {
        var lastElapsed = 0.0
        var clockStarted = false
        var ticking = false
    }
}
