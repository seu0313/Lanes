package io.github.seu0313.lanes

import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.expm1
import kotlin.math.sin
import kotlin.math.sqrt

internal sealed interface Easing {
    fun validFor(duration: Double): Boolean
    fun interpolate(progress: Double, duration: Double): Double

    fun value(progress: Double, duration: Double): Double = when {
        progress <= 0.0 -> 0.0
        progress >= 1.0 -> 1.0
        else -> interpolate(progress, duration)
    }

    data object Linear : Easing {
        override fun validFor(duration: Double) = true
        override fun interpolate(progress: Double, duration: Double) = progress
    }

    data class Bezier(val x1: Double, val y1: Double, val x2: Double, val y2: Double) : Easing {
        override fun validFor(duration: Double): Boolean =
            x1 in 0.0..1.0 && x2 in 0.0..1.0 && y1.isFinite() && y2.isFinite()

        override fun interpolate(progress: Double, duration: Double): Double {
            if (x1 == y1 && x2 == y2) return progress
            var lower = 0.0
            var upper = 1.0
            repeat(52) {
                val middle = (lower + upper) / 2.0
                val x = cubic(middle, x1, x2)
                if (x == progress) return cubic(middle, y1, y2)
                if (x < progress) lower = middle else upper = middle
            }
            return cubic((lower + upper) / 2.0, y1, y2)
        }

        private fun cubic(t: Double, control1: Double, control2: Double): Double {
            val u = 1.0 - t
            return (3.0 * u * u * t) * control1 + (3.0 * u * t * t) * control2 + t * t * t
        }
    }

    data class Spring(val dampingRatio: Double, val stiffness: Double) : Easing {
        override fun validFor(duration: Double): Boolean =
            dampingRatio.isFinite() && dampingRatio >= 0.0 &&
                stiffness.isFinite() && stiffness > 0.0 && (sqrt(stiffness) * duration).isFinite()

        override fun interpolate(progress: Double, duration: Double): Double {
            val phase = (sqrt(stiffness) * duration) * progress
            if (dampingRatio <= 1.0) {
                val decay = dampingRatio * phase
                val angle = phase * sqrt((1.0 - dampingRatio) * (1.0 + dampingRatio))
                val sinc = if (angle == 0.0) 1.0 else sin(angle) / angle
                val envelope = exp(-decay)
                return 1.0 - (envelope * cos(angle) + (decay * envelope) * sinc)
            }

            if (phase == 0.0) return 0.0
            val root = sqrt((dampingRatio - 1.0) / dampingRatio) * sqrt(1.0 + 1.0 / dampingRatio)
            val slowDecay = exp(-(phase / dampingRatio) / (1.0 + root))
            val rootSeparation = 2.0 * root * (dampingRatio * phase)
            return 1.0 - slowDecay * (1.0 - 0.5 * (1.0 / root - 1.0) * expm1(-rootSeparation))
        }
    }
}
