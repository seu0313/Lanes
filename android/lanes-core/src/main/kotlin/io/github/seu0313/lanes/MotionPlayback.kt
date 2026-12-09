package io.github.seu0313.lanes

sealed interface MotionRepeat {
    data object Once : MotionRepeat
    /** Total iterations, including the first. */
    data class Count(val iterations: Int) : MotionRepeat
    data object Forever : MotionRepeat
}

enum class MotionOutcome { Finished, Cancelled, TargetLost }
enum class MotionDirection { Forward, Backward }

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

    val isRunning: Boolean get() = run?.flight != null
    val isPrepared: Boolean get() = run != null
    val currentTime: Double get() = run?.position ?: 0.0

    /** Captures one baseline per affected target before applying any frame. */
    fun play(
        schedule: MotionSchedule,
        repeating: MotionRepeat = MotionRepeat.Once,
        captureBaseline: (String, Set<MotionChannel>) -> MotionPose?,
        isTargetAvailable: (String) -> Boolean,
        applyFrame: (MotionFrame) -> Unit,
        completion: (MotionOutcome) -> Unit = {},
    ) = configure(schedule, repeating, captureBaseline, isTargetAvailable, applyFrame, completion, prepareOnly = false)

    /** Captures a schedule for seekable playback without applying a frame. */
    fun prepare(
        schedule: MotionSchedule,
        repeating: MotionRepeat = MotionRepeat.Once,
        captureBaseline: (String, Set<MotionChannel>) -> MotionPose?,
        isTargetAvailable: (String) -> Boolean,
        applyFrame: (MotionFrame) -> Unit,
        completion: (MotionOutcome) -> Unit = {},
    ) = configure(schedule, repeating, captureBaseline, isTargetAvailable, applyFrame, completion, prepareOnly = true)

    private fun configure(
        schedule: MotionSchedule,
        repeating: MotionRepeat,
        captureBaseline: (String, Set<MotionChannel>) -> MotionPose?,
        isTargetAvailable: (String) -> Boolean,
        applyFrame: (MotionFrame) -> Unit,
        completion: (MotionOutcome) -> Unit,
        prepareOnly: Boolean,
    ) {
        if (run != null || preparing || stopping) throw MotionException("Motion playback is busy")
        val total = totalDuration(schedule.duration, repeating)
        if (schedule.targetChannels.isEmpty()) {
            if (!prepareOnly) completion(MotionOutcome.Finished)
            return
        }

        preparing = true
        val next: Run
        val start: Double?
        try {
            val baselines = schedule.targetChannels.mapValues { (id, channels) ->
                captureBaseline(id, channels) ?: throw MotionException("Missing target '$id'")
            }
            val sampler = schedule.resolve(baselines)
            for (id in schedule.targetChannels.keys) {
                if (!isTargetAvailable(id)) throw MotionException("Missing target '$id'")
            }
            start = if (prepareOnly) null else clockTime()
            next = Run(schedule.duration, total, prepareOnly, schedule.targetChannels.keys,
                sampler, isTargetAvailable, applyFrame, completion)
        } finally {
            preparing = false
        }

        run = next
        if (start != null) begin(next, MotionDirection.Forward, start)
    }

    fun resume(direction: MotionDirection = MotionDirection.Forward) {
        if (preparing || stopping) throw MotionException("Motion playback is busy")
        val next = run ?: return
        val flight = next.flight
        if (!next.retained || flight?.direction == direction) return
        val time = clockTime()
        if (run !== next || next.flight !== flight) return

        if (direction == MotionDirection.Forward && next.position == next.totalDuration) next.position = 0.0
        if (direction == MotionDirection.Backward && next.position == 0.0) {
            next.position = next.totalDuration ?: next.duration
        }
        begin(next, direction, time)
    }

    fun pause() {
        run?.takeIf { it.retained }?.let(::stopFlight)
    }

    /** Applies a frame at an absolute time in seconds. */
    fun seek(seconds: Double) {
        if (!seconds.isFinite()) throw MotionException("Motion seek time must be finite")
        if (preparing || stopping) throw MotionException("Motion playback is busy")
        val next = run ?: return
        if (!next.retained) return
        val position = seconds.coerceIn(0.0, next.totalDuration ?: Double.MAX_VALUE)
        val flight = next.flight
        if (flight != null) {
            val time = clockTime()
            if (run !== next || next.flight !== flight) return
            next.position = position
            begin(next, flight.direction, time)
        } else if (targetsAreAvailable(next)) {
            next.position = position
            apply(next)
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

    private fun clockTime(): Double {
        val time = clock.now
        if (!time.isFinite()) throw MotionException("Invalid clock time")
        return time
    }

    private fun begin(next: Run, direction: MotionDirection, start: Double) {
        stopFlight(next)
        val flight = Flight(start, next.position, direction)
        next.flight = flight
        next.started = true
        if (next.retained && !targetsAreAvailable(next)) return
        if (run !== next || next.flight !== flight) return
        apply(next)
        if (run !== next || next.flight !== flight) return
        try {
            flight.clockStarted = true
            clock.start { time -> tick(time, next, flight) }
        } catch (error: Exception) {
            clear(next)
            throw error
        }
    }

    private fun targetsAreAvailable(next: Run): Boolean {
        for (id in next.targetIds) {
            val available = next.isTargetAvailable(id)
            if (run !== next) return false
            if (!available) {
                finish(next, MotionOutcome.TargetLost)
                return false
            }
        }
        return true
    }

    private fun tick(time: Double, next: Run, flight: Flight) {
        if (run !== next || next.flight !== flight || flight.ticking || !time.isFinite()) return
        flight.ticking = true
        try {
            if (!targetsAreAvailable(next) || next.flight !== flight) return
            val elapsed = (time - flight.start).coerceIn(flight.lastElapsed, Double.MAX_VALUE)
            flight.lastElapsed = elapsed
            val finished = when (flight.direction) {
                MotionDirection.Forward -> {
                    next.position = minOf(flight.position + elapsed, next.totalDuration ?: Double.MAX_VALUE)
                    next.position == next.totalDuration
                }
                MotionDirection.Backward -> {
                    next.position = maxOf(0.0, flight.position - elapsed)
                    next.position == 0.0
                }
            }
            apply(next)
            if (finished && next.flight === flight) finish(next, MotionOutcome.Finished)
        } catch (error: Exception) {
            if (next.flight === flight) clear(next)
            throw error
        } finally {
            flight.ticking = false
        }
    }

    private fun apply(next: Run) {
        try {
            val time = if (next.position == next.totalDuration) next.duration else iterationTime(next.position, next.duration)
            next.applyFrame(next.sampler.sample(time))
        } catch (error: Exception) {
            clear(next)
            throw error
        }
    }

    private fun iterationTime(elapsed: Double, duration: Double): Double {
        if (elapsed < duration) return elapsed
        val nearest = Math.rint(elapsed / duration)
        if (nearest < 4_503_599_627_370_496.0 && nearest * duration == elapsed) return 0.0
        return elapsed % duration
    }

    private fun finish(next: Run, outcome: MotionOutcome) {
        if (run !== next) return
        if (!next.retained || outcome != MotionOutcome.Finished) run = null
        stopFlight(next)
        if (!next.started) return
        next.started = false
        next.completion(outcome)
    }

    private fun clear(next: Run) {
        if (run !== next) return
        run = null
        stopFlight(next)
    }

    private fun stopFlight(next: Run) {
        val flight = next.flight
        next.flight = null
        if (flight?.clockStarted == true) {
            stopping = true
            try {
                clock.stop()
            } finally {
                stopping = false
            }
        }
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

    private class Flight(val start: Double, val position: Double, val direction: MotionDirection) {
        var lastElapsed = 0.0
        var clockStarted = false
        var ticking = false
    }

    private class Run(
        val duration: Double,
        val totalDuration: Double?,
        val retained: Boolean,
        val targetIds: Set<String>,
        val sampler: MotionSampler,
        val isTargetAvailable: (String) -> Boolean,
        val applyFrame: (MotionFrame) -> Unit,
        val completion: (MotionOutcome) -> Unit,
    ) {
        var position = 0.0
        var flight: Flight? = null
        var started = false
    }
}
