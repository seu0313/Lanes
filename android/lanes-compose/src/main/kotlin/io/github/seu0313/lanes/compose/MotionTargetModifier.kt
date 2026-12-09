package io.github.seu0313.lanes.compose

import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.platform.InspectorInfo
import io.github.seu0313.lanes.MotionColor
import io.github.seu0313.lanes.MotionProjection
import kotlin.math.roundToInt

/**
 * Attaches this layout to [timeline] as the target [id] while it is in the composition.
 *
 * Frames are applied in the draw phase: the content is transformed about its center, faded,
 * and drawn over [background] without recomposing or relayout. Layout and hit testing keep the
 * untransformed bounds. When the timeline animates `backgroundColor`, pass the resting color as
 * [background] instead of using `Modifier.background`, so the animated color replaces it.
 */
fun Modifier.motionTarget(id: String, timeline: ComposeMotionTimeline, background: Color? = null): Modifier =
    this then MotionTargetElement(id, timeline.state, background)

private class MotionTargetElement(
    val id: String,
    val timeline: ComposeMotionTimeline.State,
    val background: Color?,
) : ModifierNodeElement<MotionTargetNode>() {
    override fun create() = MotionTargetNode(id, timeline, background?.toMotionColor())

    override fun update(node: MotionTargetNode) = node.update(id, timeline, background?.toMotionColor())

    override fun InspectorInfo.inspectableProperties() {
        name = "motionTarget"
        properties["id"] = id
        properties["background"] = background
    }

    // Compare the shared state by identity, not by value.
    override fun equals(other: Any?) =
        other is MotionTargetElement && other.id == id && other.timeline === timeline && other.background == background

    override fun hashCode() = (id.hashCode() * 31 + System.identityHashCode(timeline)) * 31 + background.hashCode()
}

private class MotionTargetNode(
    private var id: String,
    private var timeline: ComposeMotionTimeline.State,
    background: MotionColor?,
) : Modifier.Node(), DrawModifierNode {
    private val target = MotionTargetState(background)

    override fun onAttach() {
        target.isAttached = true
        target.onInvalidate = { invalidateDraw() }
        timeline.register(id, target)
    }

    override fun onDetach() {
        target.isAttached = false
        target.onInvalidate = {}
        timeline.unregister(id, target)
    }

    fun update(id: String, timeline: ComposeMotionTimeline.State, background: MotionColor?) {
        if (id != this.id || timeline !== this.timeline) {
            if (isAttached) this.timeline.unregister(this.id, target)
            this.id = id
            this.timeline = timeline
            if (isAttached) timeline.register(id, target)
        }
        if (background != target.background) {
            target.background = background
            invalidateDraw()
        }
    }

    override fun ContentDrawScope.draw() {
        val pose = target.transform
        val scale = density
        val projection = if (pose.isEmpty()) null else {
            MotionProjection.project(pose, size.width / scale.toDouble(), size.height / scale.toDouble())
        }
        val matrix = projection?.let {
            val values = it.toComposeMatrix(scale)
            if (!it.isVisible || values.values.any { value -> !value.isFinite() }) return
            values
        }
        val opacity = target.opacity
        if (opacity != null && opacity <= 0.0) return
        val fill = target.backgroundColor ?: target.background

        withTransform({ matrix?.let { transform(it) } }) {
            val canvas = drawContext.canvas.nativeCanvas
            val layer = if (opacity != null && opacity < 1.0) {
                canvas.saveLayerAlpha(null, (opacity * 255).roundToInt())
            } else null
            fill?.let { drawRect(it.toComposeColor()) }
            this@draw.drawContent()
            layer?.let(canvas::restoreToCount)
        }
    }
}

/**
 * Converts a projection measured in dp from the target's top-left corner into a Compose matrix
 * in pixels. This matches the View adapter's `animationMatrix`, including perspective.
 */
internal fun MotionProjection.toComposeMatrix(density: Float): Matrix {
    val matrix = Matrix()
    val values = matrix.values
    values[Matrix.ScaleX] = xx.toFloat()
    values[Matrix.SkewX] = xy.toFloat()
    values[Matrix.TranslateX] = (xOffset * density).toFloat()
    values[Matrix.SkewY] = yx.toFloat()
    values[Matrix.ScaleY] = yy.toFloat()
    values[Matrix.TranslateY] = (yOffset * density).toFloat()
    values[Matrix.Perspective0] = (wx / density).toFloat()
    values[Matrix.Perspective1] = (wy / density).toFloat()
    values[Matrix.Perspective2] = wOffset.toFloat()
    return matrix
}

internal fun Color.toMotionColor(): MotionColor {
    val srgb = convert(ColorSpaces.Srgb)
    return MotionColor(
        srgb.red.toDouble().coerceIn(0.0, 1.0),
        srgb.green.toDouble().coerceIn(0.0, 1.0),
        srgb.blue.toDouble().coerceIn(0.0, 1.0),
        srgb.alpha.toDouble().coerceIn(0.0, 1.0),
    )
}

internal fun MotionColor.toComposeColor(): Color =
    Color(red.toFloat(), green.toFloat(), blue.toFloat(), alpha.toFloat(), ColorSpaces.Srgb)
