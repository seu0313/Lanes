package io.github.seu0313.lanes

import kotlin.math.cos
import kotlin.math.sin

/** A planar homogeneous transform for coordinates measured from the target's top-left corner. */
data class MotionProjection(
    val xx: Double, val xy: Double, val xOffset: Double,
    val yx: Double, val yy: Double, val yOffset: Double,
    val wx: Double, val wy: Double, val wOffset: Double,
    val isVisible: Boolean,
) {
    companion object {
        const val PerspectiveDepth = 800.0

        private val hidden = MotionProjection(1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)

        /** Rotates X, Y, Z, then applies scale, translation, and perspective about the bounds center. */
        fun project(pose: MotionPose, width: Double, height: Double): MotionProjection {
            if (!width.isFinite() || !height.isFinite() || width < 0.0 || height < 0.0) return hidden

            val ax = pose.scalar(MotionChannel.RotateX)
            val ay = pose.scalar(MotionChannel.RotateY)
            val az = pose.scalar(MotionChannel.RotateZ)
            val cx = cos(ax)
            val cy = cos(ay)
            val cz = cos(az)
            val sx = sin(ax)
            val sy = sin(ay)
            val sz = sin(az)
            val scaleX = pose.scalar(MotionChannel.ScaleX)
            val scaleY = pose.scalar(MotionChannel.ScaleY)
            val scaleZ = pose.scalar(MotionChannel.ScaleZ)
            val translateX = pose.scalar(MotionChannel.TranslateX)
            val translateY = pose.scalar(MotionChannel.TranslateY)
            val translateZ = pose.scalar(MotionChannel.TranslateZ)

            // The plane starts at z = 0, so only the rotated x and y basis vectors are needed.
            val basisXX = cy * cz * scaleX
            val basisXY = (sx * sy * cz - cx * sz) * scaleX
            val basisYX = cy * sz * scaleY
            val basisYY = (sx * sy * sz + cx * cz) * scaleY
            val wx = -(-sy * scaleZ) / PerspectiveDepth
            val wy = -(sx * cy * scaleZ) / PerspectiveDepth
            val centerW = 1.0 - translateZ / PerspectiveDepth
            val halfWidth = width / 2.0
            val halfHeight = height / 2.0
            val visible = listOf(-halfWidth, halfWidth).all { x ->
                listOf(-halfHeight, halfHeight).all { y ->
                    val w = wx * x + wy * y + centerW
                    w.isFinite() && w > 0.0
                }
            }

            val xx = basisXX + halfWidth * wx
            val xy = basisXY + halfWidth * wy
            val yx = basisYX + halfHeight * wx
            val yy = basisYY + halfHeight * wy
            val xOffset = translateX + halfWidth * centerW - halfWidth * xx - halfHeight * xy
            val yOffset = translateY + halfHeight * centerW - halfWidth * yx - halfHeight * yy
            val wOffset = centerW - halfWidth * wx - halfHeight * wy
            val components = listOf(xx, xy, xOffset, yx, yy, yOffset, wx, wy, wOffset)
            if (components.any { !it.isFinite() }) return hidden
            return MotionProjection(xx, xy, xOffset, yx, yy, yOffset, wx, wy, wOffset, visible)
        }

        private fun MotionPose.scalar(channel: MotionChannel): Double =
            ((get(channel) ?: channel.defaultValue) as MotionValue.Scalar).value
    }
}
