package io.github.seu0313.lanes.view

import android.animation.ValueAnimator
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.os.Looper
import android.view.Choreographer
import android.view.View
import java.lang.ref.WeakReference
import kotlin.math.roundToInt
import io.github.seu0313.lanes.MotionChannel
import io.github.seu0313.lanes.MotionClock
import io.github.seu0313.lanes.MotionColor
import io.github.seu0313.lanes.MotionDocument
import io.github.seu0313.lanes.MotionDirection
import io.github.seu0313.lanes.MotionException
import io.github.seu0313.lanes.MotionOutcome
import io.github.seu0313.lanes.MotionPlayback
import io.github.seu0313.lanes.MotionPose
import io.github.seu0313.lanes.MotionProjection
import io.github.seu0313.lanes.MotionRepeat
import io.github.seu0313.lanes.MotionSchedule
import io.github.seu0313.lanes.MotionValue

/** Plays portable timelines on weakly registered, attached Views. Call on the main thread. */
class ViewMotionPlayer {
    private val bindings = mutableMapOf<String, Binding>()
    private val playback: MotionPlayback
    private var activeTargets: Map<String, Binding>? = null

    init {
        checkMainThread()
        playback = MotionPlayback(ChoreographerClock())
    }

    val isRunning: Boolean
        get() {
            checkMainThread()
            return playback.isRunning
        }

    internal val isPrepared: Boolean
        get() {
            checkMainThread()
            return playback.isPrepared
        }

    internal val currentTime: Double
        get() {
            checkMainThread()
            return playback.currentTime
        }

    fun bind(id: String, view: View) {
        checkMainThread()
        require(id.isNotEmpty()) { "Target ID must be nonempty" }
        if (bindings[id]?.view?.get() != null) throw MotionException("Target '$id' is already bound")
        if (bindings.values.any { it.view.get() === view }) throw MotionException("View is already bound")
        val player = WeakReference(this)
        val binding = Binding(view)
        binding.onDetach = {
            player.get()?.let { owner ->
                if (owner.activeTargets?.get(id) === binding) owner.targetLost()
            }
        }
        bindings[id] = binding
        view.addOnAttachStateChangeListener(binding)
        view.addOnLayoutChangeListener(binding)
    }

    fun unbind(id: String) {
        checkMainThread()
        val binding = bindings.remove(id) ?: return
        binding.view.get()?.let { view ->
            view.removeOnAttachStateChangeListener(binding)
            view.removeOnLayoutChangeListener(binding)
        }
        if (activeTargets?.get(id) === binding) targetLost()
    }

    /** Selects the reduced-motion timeline when the system has disabled animators. */
    fun play(
        document: MotionDocument,
        repeating: MotionRepeat = MotionRepeat.Once,
        reducedMotion: Boolean = !ValueAnimator.areAnimatorsEnabled(),
        completion: (MotionOutcome) -> Unit = {},
    ) {
        checkMainThread()
        play(document.compile(reducedMotion), repeating, completion)
    }

    fun play(
        schedule: MotionSchedule,
        repeating: MotionRepeat = MotionRepeat.Once,
        completion: (MotionOutcome) -> Unit = {},
    ) = configure(schedule, repeating, completion, prepareOnly = false)

    internal fun prepare(schedule: MotionSchedule, completion: (MotionOutcome) -> Unit) =
        configure(schedule, MotionRepeat.Once, completion, prepareOnly = true)

    internal fun resume(direction: MotionDirection) {
        checkMainThread()
        playback.resume(direction)
    }

    internal fun pause() {
        checkMainThread()
        playback.pause()
    }

    internal fun seek(seconds: Double) {
        checkMainThread()
        playback.seek(seconds)
    }

    private fun configure(
        schedule: MotionSchedule,
        repeating: MotionRepeat,
        completion: (MotionOutcome) -> Unit,
        prepareOnly: Boolean,
    ) {
        checkMainThread()
        val targets = mutableMapOf<String, Binding>()
        fun availableView(id: String): View? {
            val binding = targets[id] ?: return null
            return binding.view.get()?.takeIf { bindings[id] === binding && it.isAttachedToWindow }
        }

        try {
            val configure = if (prepareOnly) playback::prepare else playback::play
            configure(
                schedule,
                repeating,
                { id, channels ->
                    bindings[id]?.let { binding ->
                        targets[id] = binding
                        availableView(id)?.let { binding.captureBaseline(it, id, channels) }
                    }
                },
                { availableView(it) != null },
                apply@{ frame ->
                    val views = frame.keys.associateWith { availableView(it) ?: run {
                        targetLost()
                        return@apply
                    } }
                    activeTargets = targets
                    for ((id, pose) in frame) {
                        if (activeTargets !== targets) break
                        targets.getValue(id).apply(views.getValue(id), pose)
                    }
                },
                { outcome ->
                    if (activeTargets === targets && (!prepareOnly || outcome != MotionOutcome.Finished)) {
                        activeTargets = null
                    }
                    completion(outcome)
                },
            )
        } catch (error: Exception) {
            if (activeTargets === targets) activeTargets = null
            throw error
        }
    }

    /** Stops playback and leaves the most recent frame in place. */
    fun cancel() {
        checkMainThread()
        playback.cancel()
        if (!playback.isPrepared) activeTargets = null
    }

    private fun targetLost() {
        playback.targetLost()
        if (!playback.isPrepared) activeTargets = null
    }
}

private class Binding(view: View) : View.OnAttachStateChangeListener, View.OnLayoutChangeListener {
    val view = WeakReference(view)
    private val transform = mutableMapOf<MotionChannel, MotionValue>()
    private var ownsMatrix = false
    private var originalMatrix: Matrix? = null
    private val matrix = Matrix()
    var onDetach: () -> Unit = {}

    fun captureBaseline(view: View, id: String, channels: Set<MotionChannel>): MotionPose = buildMap {
        putAll(transform)
        if (MotionChannel.Opacity in channels) {
            put(MotionChannel.Opacity, MotionValue.Scalar(view.alpha.toDouble()))
        }
        if (MotionChannel.BackgroundColor in channels) {
            val color = when (val background = view.background) {
                null -> MotionColor.Clear
                is ColorDrawable -> background.color.toMotionColor()
                is GradientDrawable -> background.color?.let { colors ->
                    colors.getColorForState(view.drawableState, colors.defaultColor).toMotionColor()
                }
                else -> null
            } ?: throw MotionException("Target '$id' needs a solid-color background for backgroundColor")
            put(MotionChannel.BackgroundColor, color)
        }
    }

    fun apply(view: View, pose: MotionPose) {
        val transformUpdate = pose.filterKeys { it.isTransform }
        if (transformUpdate.isNotEmpty()) {
            if (!ownsMatrix) {
                ownsMatrix = true
                originalMatrix = view.animationMatrix?.let(::Matrix)
            }
            transform.putAll(transformUpdate)
            renderTransform(view)
        }

        (pose[MotionChannel.Opacity] as? MotionValue.Scalar)?.let { view.alpha = it.value.toFloat() }
        (pose[MotionChannel.BackgroundColor] as? MotionColor)?.let { color ->
            val argb = color.toArgb()
            when (val background = view.background) {
                is ColorDrawable -> (background.mutate() as ColorDrawable).color = argb
                is GradientDrawable -> (background.mutate() as GradientDrawable).setColor(argb)
                else -> view.setBackgroundColor(argb)
            }
        }
    }

    override fun onViewAttachedToWindow(view: View) = Unit

    override fun onViewDetachedFromWindow(view: View) = onDetach()

    override fun onLayoutChange(
        view: View,
        left: Int, top: Int, right: Int, bottom: Int,
        oldLeft: Int, oldTop: Int, oldRight: Int, oldBottom: Int,
    ) {
        if (ownsMatrix) renderTransform(view)
    }

    private fun renderTransform(view: View) {
        val density = view.resources.displayMetrics.density.toDouble()
        val projection = MotionProjection.project(transform, view.width / density, view.height / density)
        val values = with(projection) {
            floatArrayOf(
                xx.toFloat(), xy.toFloat(), (xOffset * density).toFloat(),
                yx.toFloat(), yy.toFloat(), (yOffset * density).toFloat(),
                (wx / density).toFloat(), (wy / density).toFloat(), wOffset.toFloat(),
            )
        }
        if (projection.isVisible && values.all { it.isFinite() }) {
            matrix.setValues(values)
            originalMatrix?.let { matrix.postConcat(it) }
        } else {
            matrix.setScale(0f, 0f)
        }
        view.animationMatrix = matrix
    }
}

private class ChoreographerClock : MotionClock {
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
    check(Looper.myLooper() === Looper.getMainLooper()) { "ViewMotionPlayer requires the main thread" }
}

private fun Int.toMotionColor() = MotionColor(
    Color.red(this) / 255.0,
    Color.green(this) / 255.0,
    Color.blue(this) / 255.0,
    Color.alpha(this) / 255.0,
)

private fun MotionColor.toArgb(): Int = Color.argb(
    (alpha * 255.0).roundToInt(),
    (red * 255.0).roundToInt(),
    (green * 255.0).roundToInt(),
    (blue * 255.0).roundToInt(),
)
