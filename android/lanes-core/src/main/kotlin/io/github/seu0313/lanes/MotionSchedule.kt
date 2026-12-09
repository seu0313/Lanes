package io.github.seu0313.lanes

typealias MotionPose = Map<MotionChannel, MotionValue>
typealias MotionFrame = Map<String, MotionPose>

/** A verified timeline. Baselines are resolved separately for each run. */
class MotionSchedule private constructor(
    val duration: Double,
    private val segments: Map<String, Map<MotionChannel, List<Segment>>>,
) {
    val targetChannels: Map<String, Set<MotionChannel>> =
        segments.mapValues { (_, channels) -> channels.keys.toSet() }

    /** Omitted channels use the identity transform, full opacity, and a clear background. */
    fun resolve(baselines: Map<String, MotionPose> = emptyMap()): MotionSampler =
        MotionSampler(segments.mapValues { (id, channels) ->
            channels.mapValues { (channel, spans) ->
                val baseline = baselines[id]?.get(channel) ?: channel.defaultValue
                if (!baseline.validFor(channel)) throw MotionException("Invalid baseline for '$id'.${channel.property}")
                var previous = baseline
                val resolved = spans.map { span ->
                    val result = Span(span.start, span.end, span.duration, span.easing, span.from ?: previous, span.to)
                    previous = span.to
                    result
                }
                Track(channel, baseline, resolved)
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
        is Node.Track -> node.steps.fold(start) { end, step -> append(step, node.target, end) }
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

    private fun append(step: Step, id: String, start: Double): Double {
        val duration = step.duration
        if (!duration.isFinite() || duration <= 0.0) throw MotionException("Invalid step duration $duration for '$id'")
        val end = start + duration
        if (!end.isFinite() || end <= start) throw MotionException("Timeline timing overflow")
        if (!step.easing.validFor(duration)) throw MotionException("Invalid easing for '$id'")

        for ((channels, from, to) in step.effects) {
            val segment = Segment(start, end, duration, step.easing, from, to)
            for (channel in channels) {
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
    val start: Double,
    val end: Double,
    val duration: Double,
    val easing: Easing,
    val from: MotionValue?,
    val to: MotionValue,
)

internal data class Span(
    val start: Double,
    val end: Double,
    val duration: Double,
    val easing: Easing,
    val from: MotionValue,
    val to: MotionValue,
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
        val progress = (time - span.start) / (span.end - span.start)
        return span.from.interpolate(span.to, span.easing.value(progress, span.duration), channel)
    }
}
