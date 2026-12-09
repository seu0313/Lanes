package io.github.seu0313.lanes

/** The easing of one motion. Matches the Lanes JSON easing types and the Swift `MotionEasing` cases. */
sealed interface MotionEasing {
    data object Linear : MotionEasing
    data object Ease : MotionEasing
    data object EaseIn : MotionEasing
    data object EaseOut : MotionEasing
    data object EaseInOut : MotionEasing

    /** A timing curve with endpoints `(0, 0)` and `(1, 1)`. The x coordinates are in `0..1`. */
    data class CubicBezier(val x1: Double, val y1: Double, val x2: Double, val y2: Double) : MotionEasing

    /** A zero-initial-velocity spring with unit mass. Stiffness is in seconds⁻². */
    data class Spring(val dampingRatio: Double, val stiffness: Double) : MotionEasing
}

/** How a [Timeline] places its children in time. Matches the Swift `TimelinePlayback` cases. */
sealed interface TimelinePlayback {
    /** Each child starts when the previous one ends. */
    data object Serial : TimelinePlayback

    /** Children start together, and the group ends when the last one finishes. */
    data object Parallel : TimelinePlayback

    /** Each child starts [delay] seconds after the previous one, and the group ends when the last one finishes. */
    data class Stagger(val delay: Double) : TimelinePlayback
}

/** A [Lane] or a nested [Timeline]. */
sealed interface TimelineContent

/**
 * Groups lanes and nested timelines, like the Swift `Timeline`. Wrap the outermost one in
 * [LanesDocument] to play it.
 *
 * ```
 * Timeline(
 *     playback = TimelinePlayback.Serial,
 *     Lane(
 *         target = "icon",
 *         playCount = 2,
 *         motions = listOf(
 *             Motion(MotionEasing.EaseOut, 0.16).translateY(to = -18).scale(to = 1.1),
 *             Motion(MotionEasing.Spring(0.68, 220.0), 0.36).translateY(to = 0).scale(to = 1),
 *         ),
 *     ),
 *     Timeline(TimelinePlayback.Stagger(0.08), titleLane, detailLane),
 * )
 * ```
 */
class Timeline(val playback: TimelinePlayback, val children: List<TimelineContent>) : TimelineContent {
    constructor(playback: TimelinePlayback, vararg children: TimelineContent) : this(playback, children.toList())

    /** A serial timeline. */
    constructor(vararg children: TimelineContent) : this(TimelinePlayback.Serial, children.toList())
}

/** Animates [target] with [motions] that play in order. The lane plays [playCount] times in a row. */
class Lane(val target: String, val playCount: Int = 1, val motions: List<Motion>) : TimelineContent

/**
 * One timed step, like the Swift `Motion`. The chained properties change together with the
 * same easing, and each call returns a new motion. A motion without properties holds for its
 * duration. Lengths are in dp and angles in radians. An omitted `from` starts from the value at
 * that moment.
 */
class Motion private constructor(
    val easing: MotionEasing,
    val duration: Double,
    internal val effects: List<Effect>,
) {
    /** Defaults to 0.3 seconds with `EaseInOut`, like the Swift initializer. */
    constructor(easing: MotionEasing = MotionEasing.EaseInOut, duration: Double = 0.3) : this(easing, duration, emptyList())

    fun translateX(from: Number? = null, to: Number) = scalar(MotionChannel.TranslateX, from, to)
    fun translateY(from: Number? = null, to: Number) = scalar(MotionChannel.TranslateY, from, to)
    fun translateZ(from: Number? = null, to: Number) = scalar(MotionChannel.TranslateZ, from, to)

    /** Scales all three axes uniformly. */
    fun scale(from: Number? = null, to: Number) = with(
        Effect(listOf(MotionChannel.ScaleX, MotionChannel.ScaleY, MotionChannel.ScaleZ), from?.scalar(), to.scalar()),
    )

    fun scaleX(from: Number? = null, to: Number) = scalar(MotionChannel.ScaleX, from, to)
    fun scaleY(from: Number? = null, to: Number) = scalar(MotionChannel.ScaleY, from, to)
    fun scaleZ(from: Number? = null, to: Number) = scalar(MotionChannel.ScaleZ, from, to)
    fun rotateX(from: Number? = null, to: Number) = scalar(MotionChannel.RotateX, from, to)
    fun rotateY(from: Number? = null, to: Number) = scalar(MotionChannel.RotateY, from, to)
    fun rotateZ(from: Number? = null, to: Number) = scalar(MotionChannel.RotateZ, from, to)
    fun opacity(from: Number? = null, to: Number) = scalar(MotionChannel.Opacity, from, to)

    fun backgroundColor(from: MotionColor? = null, to: MotionColor) =
        with(Effect(listOf(MotionChannel.BackgroundColor), from, to))

    private fun scalar(channel: MotionChannel, from: Number?, to: Number) =
        with(Effect(listOf(channel), from?.scalar(), to.scalar()))

    private fun with(effect: Effect) = Motion(easing, duration, effects + effect)
}

/**
 * Builds a playable document from a declared timeline and an optional reduced-motion timeline,
 * usually a short opacity-only sequence. Both are validated now and throw [MotionException] for
 * the same problems as a loaded document, such as overlapping writes to one property.
 */
fun LanesDocument(timeline: TimelineContent, reducedMotion: TimelineContent? = null): LanesDocument =
    LanesDocument.of(listOf(timeline.toNode()), reducedMotion?.let { listOf(it.toNode()) })

private fun TimelineContent.toNode(): Node = when (this) {
    is Lane -> {
        if (target.isEmpty()) throw MotionException("Lane target must be nonempty")
        Node.Lane(target, motions.map { Step(it.duration, it.easing.toEasing(), it.effects) }, playCount)
    }
    is Timeline -> {
        val nodes = children.map { it.toNode() }
        when (val playback = playback) {
            TimelinePlayback.Serial -> Node.Serial(nodes)
            TimelinePlayback.Parallel -> Node.Stagger(0.0, nodes)
            is TimelinePlayback.Stagger -> Node.Stagger(playback.delay, nodes)
        }
    }
}

private fun Number.scalar() = MotionValue.Scalar(toDouble())

internal fun MotionEasing.toEasing(): Easing = when (this) {
    MotionEasing.Linear -> Easing.Linear
    MotionEasing.Ease -> Easing.Bezier(0.25, 0.1, 0.25, 1.0)
    MotionEasing.EaseIn -> Easing.Bezier(0.42, 0.0, 1.0, 1.0)
    MotionEasing.EaseOut -> Easing.Bezier(0.0, 0.0, 0.58, 1.0)
    MotionEasing.EaseInOut -> Easing.Bezier(0.42, 0.0, 0.58, 1.0)
    is MotionEasing.CubicBezier -> Easing.Bezier(x1, y1, x2, y2)
    is MotionEasing.Spring -> Easing.Spring(dampingRatio, stiffness)
}
