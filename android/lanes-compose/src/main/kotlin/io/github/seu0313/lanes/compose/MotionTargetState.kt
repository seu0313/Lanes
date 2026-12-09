package io.github.seu0313.lanes.compose

import io.github.seu0313.lanes.MotionChannel
import io.github.seu0313.lanes.MotionColor
import io.github.seu0313.lanes.MotionPose
import io.github.seu0313.lanes.MotionValue

/**
 * The rendering state of one mounted target. Each modifier node owns its own instance, so a
 * replacement node never shares state with the node it replaced. Use on the main thread.
 */
internal class MotionTargetState(var background: MotionColor? = null) {
    /** True between the node's attach and detach. Runs only write to attached targets. */
    var isAttached = false

    /** Requests a redraw after a frame changes the applied values. */
    var onInvalidate: () -> Unit = {}

    private val appliedTransform = mutableMapOf<MotionChannel, MotionValue>()

    /** The most recent transform channels. Later runs inherit them as their baseline. */
    val transform: MotionPose get() = appliedTransform

    /** The applied opacity, or `null` when no run has animated opacity on this target. */
    var opacity: Double? = null
        private set

    /** The applied background, or `null` when no run has animated the background on this target. */
    var backgroundColor: MotionColor? = null
        private set

    /** Starting values for the channels a run animates, read once when the run is prepared. */
    fun captureBaseline(channels: Set<MotionChannel>): MotionPose = buildMap {
        putAll(appliedTransform)
        if (MotionChannel.Opacity in channels) put(MotionChannel.Opacity, MotionValue.Scalar(opacity ?: 1.0))
        if (MotionChannel.BackgroundColor in channels) {
            put(MotionChannel.BackgroundColor, backgroundColor ?: background ?: MotionColor.Clear)
        }
    }

    /** Applies only the channels present in [pose] and keeps every other value. */
    fun apply(pose: MotionPose) {
        for ((channel, value) in pose) {
            when {
                channel.isTransform -> appliedTransform[channel] = value
                channel == MotionChannel.Opacity -> opacity = (value as MotionValue.Scalar).value
                channel == MotionChannel.BackgroundColor -> backgroundColor = value as MotionColor
            }
        }
        onInvalidate()
    }
}
