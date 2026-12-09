package io.github.seu0313.lanes

import java.math.BigDecimal
import kotlin.math.abs
import kotlin.math.pow

/** A sampled property. Uniform scale always resolves to the three individual axes. */
enum class MotionChannel(val property: String) {
    TranslateX("translateX"), TranslateY("translateY"), TranslateZ("translateZ"),
    ScaleX("scaleX"), ScaleY("scaleY"), ScaleZ("scaleZ"),
    RotateX("rotateX"), RotateY("rotateY"), RotateZ("rotateZ"),
    Opacity("opacity"), BackgroundColor("backgroundColor");

    val isTransform: Boolean get() = this != Opacity && this != BackgroundColor

    internal val defaultValue: MotionValue
        get() = when (this) {
            ScaleX, ScaleY, ScaleZ, Opacity -> MotionValue.Scalar(1.0)
            BackgroundColor -> MotionColor.Clear
            else -> MotionValue.Scalar(0.0)
        }
}

sealed interface MotionValue {
    data class Scalar(val value: Double) : MotionValue
}

/** An sRGB-encoded color with linear alpha. All components are in 0..1. */
data class MotionColor(val red: Double, val green: Double, val blue: Double, val alpha: Double = 1.0) : MotionValue {
    companion object {
        val Clear = MotionColor(0.0, 0.0, 0.0, 0.0)
    }

    internal fun isValid(): Boolean =
        red in 0.0..1.0 && green in 0.0..1.0 && blue in 0.0..1.0 && alpha in 0.0..1.0

    internal fun interpolate(end: MotionColor, eased: Double): MotionColor {
        val progress = eased.coerceIn(0.0, 1.0)
        if (progress == 0.0 || this == end) return this
        if (progress == 1.0) return end

        val startWeight = (1.0 - progress) * alpha
        val endWeight = progress * end.alpha
        val mixedAlpha = startWeight + endWeight
        if (mixedAlpha <= 0.0) return Clear
        val startShare = startWeight / mixedAlpha
        val endShare = endWeight / mixedAlpha

        return MotionColor(
            encode(startShare * decode(red) + endShare * decode(end.red)),
            encode(startShare * decode(green) + endShare * decode(end.green)),
            encode(startShare * decode(blue) + endShare * decode(end.blue)),
            mixedAlpha,
        )
    }

    private fun decode(value: Double): Double =
        if (value <= 0.04045) value / 12.92 else ((value + 0.055) / 1.055).pow(2.4)

    private fun encode(value: Double): Double = when {
        value <= 0.0031308 -> 12.92 * value
        value >= 1.0 -> 1.0
        else -> 1.055 * value.pow(1.0 / 2.4) - 0.055
    }
}

internal fun MotionValue.validFor(channel: MotionChannel): Boolean = when (this) {
    is MotionColor -> channel == MotionChannel.BackgroundColor && isValid()
    is MotionValue.Scalar -> when (channel) {
        MotionChannel.BackgroundColor -> false
        MotionChannel.Opacity -> value in 0.0..1.0
        else -> value.isFinite()
    }
}

internal fun MotionValue.interpolate(to: MotionValue, eased: Double, channel: MotionChannel): MotionValue =
    when (this) {
        is MotionColor -> interpolate(to as MotionColor, eased)
        is MotionValue.Scalar -> {
            val progress = if (channel == MotionChannel.Opacity) eased.coerceIn(0.0, 1.0) else eased
            val end = (to as MotionValue.Scalar).value
            if (progress == 0.0 || value == end) this
            else if (progress == 1.0) to
            else MotionValue.Scalar(interpolateScalar(value, end, progress))
        }
    }

private fun interpolateScalar(from: Double, to: Double, progress: Double): Double {
    if (progress in 0.0..1.0) {
        val value = from * (1.0 - progress) + to * progress
        return value.coerceIn(minOf(from, to), maxOf(from, to))
    }

    val delta = to - from
    val value = if (delta.isFinite()) {
        multiplyAdd(delta, progress, from)
    } else {
        val magnitude = maxOf(abs(from), abs(to))
        val normalizedFrom = from / magnitude
        val normalizedDelta = to / magnitude - normalizedFrom
        multiplyAdd(normalizedDelta, progress, normalizedFrom) * magnitude
    }
    return value.coerceIn(-Double.MAX_VALUE, Double.MAX_VALUE)
}

// Fused multiply-add for overshoot. Android only exposes Math.fma from API 33.
private fun multiplyAdd(multiplier: Double, progress: Double, offset: Double): Double =
    BigDecimal(multiplier).multiply(BigDecimal(progress)).add(BigDecimal(offset)).toDouble()
