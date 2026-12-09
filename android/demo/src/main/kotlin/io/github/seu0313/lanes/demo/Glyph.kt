package io.github.seu0313.lanes.demo

import android.graphics.Canvas
import android.graphics.Paint
import androidx.core.graphics.PathParser

/** The demo icons as round strokes on a 24-unit grid. The web demo draws the same path data. */
internal enum class Glyph(vararg strokes: Pair<String, Float>) {
    Check("M6 12.5 10.5 17 18.5 8" to 2.4f),
    Replay("M12 6A7 7 0 1 1 5 13M14.5 3.5 12 6l2.5 2.5" to 2.2f),
    Airplane("M6 10.6 19.6 15.6" to 3.4f, "M13 13.2 9.6 6.8M7.4 11.2 4.6 8" to 3f, "M3.5 20.5h17" to 2f);

    private val paths = strokes.map { (data, width) -> PathParser.createPathFromPathData(data) to width }

    /** Draws the glyph in a [size] pixel square whose top-left corner is at ([left], [top]). */
    fun draw(canvas: Canvas, left: Float, top: Float, size: Float, color: Int) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
            this.color = color
        }
        canvas.save()
        canvas.translate(left, top)
        canvas.scale(size / 24f, size / 24f)
        for ((path, width) in paths) {
            paint.strokeWidth = width
            canvas.drawPath(path, paint)
        }
        canvas.restore()
    }
}

/** The Arrival scene colors, shared with the iOS and web demos. */
internal object ArrivalColors {
    const val Backdrop = 0xFF151126.toInt()
    const val Accent = 0xFFB8A1FF.toInt()
    const val Ink = 0xFF1F1738.toInt()
    const val CardTop = 0xFF422B61.toInt()
    const val CardBottom = 0xFF261A40.toInt()
    const val BarStart = 0xFF734FCF.toInt()
    const val CardBorder = 0x4DB8A1FF
    const val IconFill = 0x21B8A1FF
    const val Detail = 0xB8FFFFFF.toInt()
}
