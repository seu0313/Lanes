package io.github.seu0313.lanes

typealias MotionPose = Map<MotionChannel, MotionValue>
typealias MotionFrame = Map<String, MotionPose>

/**
 * The time a step writes to a target, with the properties it writes, for timeline displays.
 * `scale` appears as its three axes.
 */
data class MotionInterval(val target: String, val start: Double, val end: Double, val properties: List<String>)

/** A verified timeline. Baselines are resolved separately for each run. */
class MotionSchedule private constructor(
    val duration: Double,
    private val segments: Map<String, Map<MotionChannel, List<Segment>>>,
) {
    val targetChannels: Map<String, Set<MotionChannel>> =
        segments.mapValues { (_, channels) -> channels.keys.toSet() }

    /** Step intervals grouped by target in timeline order, then sorted by start time. */
    val intervals: List<MotionInterval> by lazy {
        segments.flatMap { (id, channels) ->
            channels.entries
                .flatMap { (channel, spans) -> spans.flatMap { it.times() }.map { it to channel } }
                .groupBy({ it.first }, { it.second })
                .map { (time, written) ->
                    MotionInterval(id, time.first, time.second, written.sorted().map { it.property })
                }
                .sortedWith(compareBy({ it.start }, { it.end }))
        }
    }

    /** Omitted channels use the identity transform, full opacity, and a clear background. */
    fun resolve(baselines: Map<String, MotionPose> = emptyMap()): MotionSampler =
        MotionSampler(segments.mapValues { (id, channels) ->
            channels.mapValues { (channel, spans) ->
                val baseline = baselines[id]?.get(channel) ?: channel.defaultValue
                if (!baseline.validFor(channel)) throw MotionException("Invalid baseline for '$id'.${channel.property}")
                Track(channel, baseline, resolveSpans(spans, baseline))
            }
        })

    internal companion object {
        fun compile(nodes: List<Node>): MotionSchedule {
            val builder = ScheduleBuilder()
            val duration = builder.appendSerial(nodes, 0.0)
            return MotionSchedule(duration, builder.sortedSegments())
        }
    }
}

/** Resolves omitted `from` values in order. Each iteration of a repeated lane restarts from the value before it. */
private fun resolveSpans(segments: List<Segment>, baseline: MotionValue): List<Span> {
    var previous = baseline
    return segments.map { segment ->
        val cycle = segment.cycle
        val span = if (cycle == null) {
            Span(segment.start, segment.end, segment.duration, segment.easing, segment.from ?: previous, segment.to)
        } else {
            val track = Track(segment.channel, previous, resolveSpans(cycle.segments, previous))
            Span(segment.start, segment.end, segment.duration, segment.easing, previous, segment.to, RepeatedTrack(cycle.duration, track))
        }
        previous = segment.to
        span
    }
}

/** Samples only the animated channels for each target, including their baselines before the first write. */
class MotionSampler internal constructor(private val tracks: Map<String, Map<MotionChannel, Track>>) {
    fun sample(time: Double): MotionFrame {
        require(time.isFinite()) { "Sample time must be finite" }
        return tracks.mapValues { (_, channels) -> channels.mapValues { (_, track) -> track.valueAt(time) } }
    }
}

private class ScheduleBuilder {
    private val segments = linkedMapOf<String, MutableMap<MotionChannel, MutableList<Segment>>>()

    fun appendSerial(nodes: List<Node>, start: Double): Double =
        nodes.fold(start) { end, node -> append(node, end) }

    private fun append(node: Node, start: Double): Double = when (node) {
        is Node.Lane -> appendLane(node, start)
        is Node.Serial -> appendSerial(node.children, start)
        is Node.Stagger -> appendStagger(node, start)
    }

    private fun appendStagger(node: Node.Stagger, start: Double): Double {
        val delay = node.delay
        if (!delay.isFinite() || delay < 0.0) throw MotionException("Invalid stagger delay $delay")
        var end = start
        var previousStart = start
        for ((index, child) in node.children.withIndex()) {
            val offset = index * delay
            val childStart = start + offset
            if (!childStart.isFinite() || (offset != 0.0 && childStart <= previousStart)) {
                throw MotionException("Timeline timing overflow")
            }
            end = maxOf(end, append(child, childStart))
            previousStart = childStart
        }
        return end
    }

    /** Stores one cycle of a repeating lane and reserves its channels until the final iteration ends. */
    private fun appendLane(lane: Node.Lane, start: Double): Double {
        val count = lane.playCount
        if (count < 1) throw MotionException("Invalid play count $count for '${lane.target}'")
        if (count == 1) return lane.steps.fold(start) { end, step -> append(step, lane.target, end) }

        val cycle = ScheduleBuilder()
        val duration = lane.steps.fold(0.0) { end, step -> cycle.append(step, lane.target, end) }
        if (duration == 0.0) return start
        val end = start + duration * count
        val lastStart = start + duration * (count - 1)
        if (!end.isFinite() || start + duration <= start || lastStart >= end) throw MotionException("Timeline timing overflow")

        cycle.sortedSegments()[lane.target]?.forEach { (channel, spans) ->
            val segment = Segment(channel, start, end, end - start, Easing.Linear, null, spans.last().to, Cycle(duration, count, spans))
            segments.getOrPut(lane.target) { linkedMapOf() }.getOrPut(channel) { mutableListOf() }.add(segment)
        }
        return end
    }

    private fun append(step: Step, id: String, start: Double): Double {
        val duration = step.duration
        if (!duration.isFinite() || duration <= 0.0) throw MotionException("Invalid step duration $duration for '$id'")
        val end = start + duration
        if (!end.isFinite() || end <= start) throw MotionException("Timeline timing overflow")
        if (!step.easing.validFor(duration)) throw MotionException("Invalid easing for '$id'")

        for ((channels, from, to) in step.effects) {
            for (channel in channels) {
                val segment = Segment(channel, start, end, duration, step.easing, from, to)
                if (from?.validFor(channel) == false) throw MotionException("Invalid from value for '$id'.${channel.property}")
                if (!to.validFor(channel)) throw MotionException("Invalid to value for '$id'.${channel.property}")
                segments.getOrPut(id) { linkedMapOf() }.getOrPut(channel) { mutableListOf() }.add(segment)
            }
        }
        return end
    }

    fun sortedSegments(): Map<String, Map<MotionChannel, List<Segment>>> =
        segments.mapValues { (id, channels) ->
            channels.mapValues { (channel, spans) ->
                val sorted = spans.sortedBy { it.start }
                for (index in 1 until sorted.size) {
                    if (sorted[index - 1].end > sorted[index].start) {
                        throw MotionException("Overlapping writes to '$id'.${channel.property}")
                    }
                }
                sorted
            }
        }
}

private data class Segment(
    val channel: MotionChannel,
    val start: Double,
    val end: Double,
    val duration: Double,
    val easing: Easing,
    val from: MotionValue?,
    val to: MotionValue,
    val cycle: Cycle? = null,
) {
    /** The active times, with each iteration of a repeated lane listed separately. */
    fun times(): List<Pair<Double, Double>> = cycle?.let { cycle ->
        (0 until cycle.count).flatMap { iteration ->
            val offset = start + cycle.duration * iteration
            cycle.segments.flatMap { it.times() }.map { (from, to) -> offset + from to offset + to }
        }
    } ?: listOf(start to end)
}

/** One iteration of a repeating lane's segments for a channel, timed from zero. */
private data class Cycle(val duration: Double, val count: Int, val segments: List<Segment>)

internal class RepeatedTrack(val duration: Double, val track: Track)

internal data class Span(
    val start: Double,
    val end: Double,
    val duration: Double,
    val easing: Easing,
    val from: MotionValue,
    val to: MotionValue,
    val repeated: RepeatedTrack? = null,
)

internal class Track(
    private val channel: MotionChannel,
    private val baseline: MotionValue,
    private val spans: List<Span>,
) {
    fun valueAt(time: Double): MotionValue {
        var lower = 0
        var upper = spans.size
        while (lower < upper) {
            val middle = lower + (upper - lower) / 2
            if (spans[middle].start <= time) lower = middle + 1 else upper = middle
        }

        if (lower == 0) return baseline
        val span = spans[lower - 1]
        if (time >= span.end) return span.to
        span.repeated?.let { return it.track.valueAt(timeWithinIteration(time, span.start, it.duration)) }
        val progress = (time - span.start) / (span.end - span.start)
        return span.from.interpolate(span.to, span.easing.value(progress, span.duration), channel)
    }
}

/** Maps timeline time into one iteration. An exact iteration boundary starts the next iteration. */
internal fun timeWithinIteration(time: Double, start: Double, duration: Double): Double {
    val elapsed = time - start
    if (time < start + duration) return elapsed
    // Compare in timeline coordinates so a nonzero start does not shift an exact boundary.
    val nearest = Math.floor(elapsed / duration + 0.5)
    if (nearest < 4_503_599_627_370_496.0 && start + nearest * duration == time) return 0.0
    return elapsed % duration
}
