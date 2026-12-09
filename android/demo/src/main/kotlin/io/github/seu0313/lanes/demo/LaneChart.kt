package io.github.seu0313.lanes.demo

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.view.View
import io.github.seu0313.lanes.MotionInterval
import kotlin.math.max

/** Intervals grouped into one row per target, in timeline order. */
internal fun laneRows(intervals: List<MotionInterval>): List<Pair<String, List<MotionInterval>>> =
    intervals.groupBy { it.target }.toList()

/** Lists what each lane writes at [time], or why nothing is writing. */
internal fun laneCaption(context: Context, intervals: List<MotionInterval>, duration: Double, time: Double): String {
    val active = intervals.filter { time >= it.start && time < it.end }
    return when {
        active.isNotEmpty() -> active.joinToString(" · ", transform = ::describe)
        time <= 0.0 -> context.getString(R.string.lanes_ready)
        time >= duration -> context.getString(R.string.lanes_finished)
        else -> context.getString(R.string.lanes_between)
    }
}

/** Shows uniform scale as one property, the way it is written in Lanes JSON. */
internal fun describe(interval: MotionInterval): String {
    val axes = listOf("scaleX", "scaleY", "scaleZ")
    val uniform = interval.properties.containsAll(axes)
    val names = interval.properties.mapNotNull { name ->
        when {
            !uniform || name !in axes -> name
            name == "scaleX" -> "scale"
            else -> null
        }
    }
    return "${interval.target}: ${names.joinToString(", ")}"
}

internal object LaneColors {
    const val Label = 0xFFD5C5ED.toInt()
    const val Track = 0xFF2C2142.toInt()
    const val Bar = 0xFF7D62B3.toInt()
    const val ActiveBar = 0xFFE2D3FF.toInt()
    const val Playhead = Color.WHITE
}

/** Draws one row per target with a bar for each step and a playhead at [time]. */
internal class LaneChartView(context: Context) : View(context) {
    private val density = resources.displayMetrics.density
    private val rowHeight = 11 * density
    private val rowGap = 6 * density
    private val labelWidth = 56 * density
    private val labelGap = 8 * density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val label = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = LaneColors.Label
        textSize = 11.5f * resources.displayMetrics.scaledDensity
        typeface = Typeface.MONOSPACE
    }
    private var rows: List<Pair<String, List<MotionInterval>>> = emptyList()
    private var duration = 0.0

    var time = 0.0
        set(value) {
            if (field != value) {
                field = value
                invalidate()
            }
        }

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    fun show(intervals: List<MotionInterval>, duration: Double) {
        rows = laneRows(intervals)
        this.duration = duration
        requestLayout()
        invalidate()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val height = if (rows.isEmpty()) 0f else rows.size * rowHeight + (rows.size - 1) * rowGap + 4 * density
        setMeasuredDimension(getDefaultSize(suggestedMinimumWidth, widthMeasureSpec), resolveSize(height.toInt(), heightMeasureSpec))
    }

    override fun onDraw(canvas: Canvas) {
        val left = labelWidth + labelGap
        val width = max(0f, this.width - left)
        val radius = rowHeight / 2
        fun x(seconds: Double) = left + if (duration > 0) (seconds / duration).toFloat() * width else 0f

        rows.forEachIndexed { index, (target, intervals) ->
            val top = 2 * density + index * (rowHeight + rowGap)
            canvas.drawText(target, 0f, top + rowHeight / 2 - (label.ascent() + label.descent()) / 2, label)
            paint.color = LaneColors.Track
            canvas.drawRoundRect(left, top, left + width, top + rowHeight, radius, radius, paint)
            for (interval in intervals) {
                paint.color = if (time >= interval.start && time < interval.end) LaneColors.ActiveBar else LaneColors.Bar
                canvas.drawRoundRect(x(interval.start), top, x(interval.end), top + rowHeight, radius, radius, paint)
            }
        }
        paint.color = LaneColors.Playhead
        val playhead = x(time.coerceIn(0.0, duration))
        canvas.drawRoundRect(playhead - density, 0f, playhead + density, height.toFloat(), density, density, paint)
    }
}
