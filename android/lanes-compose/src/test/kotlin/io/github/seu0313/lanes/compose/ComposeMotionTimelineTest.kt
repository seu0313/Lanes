package io.github.seu0313.lanes.compose

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import io.github.seu0313.lanes.MotionChannel
import io.github.seu0313.lanes.MotionClock
import io.github.seu0313.lanes.MotionColor
import io.github.seu0313.lanes.MotionDocument
import io.github.seu0313.lanes.MotionException
import io.github.seu0313.lanes.MotionOutcome
import io.github.seu0313.lanes.MotionProjection
import io.github.seu0313.lanes.MotionValue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class ComposeMotionTimelineTest {
    private class ManualClock : MotionClock {
        override var now = 0.0
        private var tick: ((Double) -> Unit)? = null
        val isRunning: Boolean get() = tick != null

        override fun start(tick: (Double) -> Unit) {
            this.tick = tick
        }

        override fun stop() {
            tick = null
        }

        fun advance(to: Double) {
            now = to
            tick?.invoke(to)
        }
    }

    private val document = MotionDocument.load("""
        {"version":1,"nodes":[{"type":"parallel","children":[
          {"type":"lane","target":"card","steps":[{"duration":1,"effects":[
            {"property":"opacity","from":0,"to":1},
            {"property":"translateY","from":40,"to":0},
            {"property":"backgroundColor","to":{"red":1,"green":0,"blue":0,"alpha":1}}
          ]}]},
          {"type":"lane","target":"badge","steps":[{"duration":0.5,"effects":[{"property":"scale","from":0.5,"to":1}]}]}
        ]}]}
    """.trimIndent())

    private val clock = ManualClock()
    private val timeline = ComposeMotionTimeline(document.compile(), clock, checkThread = {})

    private fun attach(id: String, background: MotionColor? = null) = MotionTargetState(background).also {
        it.isAttached = true
        timeline.state.register(id, it)
    }

    private fun MotionTargetState.scalar(channel: MotionChannel) = (transform[channel] as MotionValue.Scalar).value

    @Test
    fun seekAppliesOnlyAnimatedChannelsFromCapturedBaselines() {
        val card = attach("card", background = MotionColor(0.0, 0.0, 1.0))
        val badge = attach("badge")
        var invalidations = 0
        card.onInvalidate = { invalidations++ }

        timeline.seek(0.5)

        assertEquals(0.5, timeline.currentTime, 0.0)
        assertEquals(0.5, card.opacity!!, 1e-9)
        assertEquals(20.0, card.scalar(MotionChannel.TranslateY), 1e-9)
        assertEquals(setOf(MotionChannel.TranslateY), card.transform.keys)
        val color = card.backgroundColor!!
        assertTrue(color.red > 0.0 && color.blue > 0.0)
        assertEquals(1.0, badge.scalar(MotionChannel.ScaleX), 1e-9)
        assertNull(badge.opacity)
        assertEquals(1, invalidations)
        assertFalse(timeline.isPlaying)
    }

    @Test
    fun playsForwardAndBackwardOnTheInjectedClock() {
        val card = attach("card")
        attach("badge")
        val outcomes = mutableListOf<MotionOutcome>()

        timeline.play { outcomes += it }
        assertTrue(timeline.isPlaying)
        assertEquals(0.0, card.opacity!!, 0.0)
        clock.advance(0.25)
        assertEquals(30.0, card.scalar(MotionChannel.TranslateY), 1e-9)
        clock.advance(2.0)
        assertEquals(listOf(MotionOutcome.Finished), outcomes)
        assertFalse(timeline.isPlaying)
        assertFalse(clock.isRunning)
        assertEquals(1.0, timeline.currentTime, 0.0)

        timeline.backward.play { outcomes += it }
        clock.advance(2.75)
        assertEquals(0.25, timeline.currentTime, 1e-9)
        assertEquals(0.25, card.opacity!!, 1e-9)
        clock.advance(4.0)
        assertEquals(listOf(MotionOutcome.Finished, MotionOutcome.Finished), outcomes)
        assertEquals(0.0, card.opacity!!, 0.0)
    }

    @Test
    fun pauseAndCancelLeaveTheLastFrame() {
        val card = attach("card")
        attach("badge")
        val outcomes = mutableListOf<MotionOutcome>()
        timeline.play { outcomes += it }
        clock.advance(0.4)
        timeline.pause()
        clock.advance(0.9)

        assertFalse(timeline.isPlaying)
        assertEquals(0.4, card.opacity!!, 1e-9)

        timeline.cancel()
        assertEquals(listOf(MotionOutcome.Cancelled), outcomes)
        assertEquals(0.4, card.opacity!!, 1e-9)
    }

    @Test
    fun replacementTargetEndsTheRunWithoutReceivingItsFrames() {
        val card = attach("card")
        attach("badge")
        val outcomes = mutableListOf<MotionOutcome>()
        timeline.play { outcomes += it }
        clock.advance(0.25)

        val replacement = attach("card")
        clock.advance(0.5)

        assertEquals(listOf(MotionOutcome.TargetLost), outcomes)
        assertEquals(0.25, card.opacity!!, 1e-9)
        assertNull(replacement.opacity)
        assertTrue(replacement.transform.isEmpty())
        assertFalse(clock.isRunning)

        timeline.seek(1.0)
        assertEquals(1.0, replacement.opacity!!, 0.0)
        assertEquals(0.25, card.opacity!!, 1e-9)
    }

    @Test
    fun detachingACapturedTargetReportsTargetLost() {
        val card = attach("card")
        attach("badge")
        val outcomes = mutableListOf<MotionOutcome>()
        timeline.play { outcomes += it }
        clock.advance(0.1)

        card.isAttached = false
        timeline.state.unregister("card", card)

        assertEquals(listOf(MotionOutcome.TargetLost), outcomes)
        assertFalse(timeline.isPlaying)
        assertThrows(MotionException::class.java) { timeline.play() }
    }

    @Test
    fun missingTargetsAreRejectedBeforeAnyFrame() {
        val card = attach("card")
        assertThrows(MotionException::class.java) { timeline.play() }
        assertNull(card.opacity)
        assertFalse(clock.isRunning)
    }

    @Test
    fun laterRunsInheritAppliedTransforms() {
        val card = attach("card")
        attach("badge")
        timeline.seek(0.5)
        val next = ComposeMotionTimeline(MotionDocument.load("""
            {"version":1,"nodes":[{"type":"lane","target":"card","steps":[
              {"duration":1,"effects":[{"property":"translateX","to":10}]}
            ]}]}
        """.trimIndent()).compile(), clock, checkThread = {})
        next.state.register("card", card)

        next.seek(1.0)

        assertEquals(10.0, card.scalar(MotionChannel.TranslateX), 0.0)
        assertEquals(20.0, card.scalar(MotionChannel.TranslateY), 1e-9)
    }

    @Test
    fun composeMatrixMatchesTheCoreProjection() {
        val pose = mapOf(
            MotionChannel.RotateY to MotionValue.Scalar(0.4),
            MotionChannel.RotateZ to MotionValue.Scalar(0.2),
            MotionChannel.ScaleX to MotionValue.Scalar(1.5),
            MotionChannel.TranslateX to MotionValue.Scalar(12.0),
        )
        val density = 2.5f
        val projection = MotionProjection.project(pose, 120.0, 80.0)
        val matrix = projection.toComposeMatrix(density)

        for ((x, y) in listOf(0.0 to 0.0, 120.0 to 0.0, 60.0 to 40.0, 120.0 to 80.0)) {
            val w = projection.wx * x + projection.wy * y + projection.wOffset
            val expectedX = (projection.xx * x + projection.xy * y + projection.xOffset) / w
            val expectedY = (projection.yx * x + projection.yy * y + projection.yOffset) / w
            val mapped = matrix.map(Offset((x * density).toFloat(), (y * density).toFloat()))
            assertEquals(expectedX * density, mapped.x.toDouble(), 1e-3)
            assertEquals(expectedY * density, mapped.y.toDouble(), 1e-3)
        }
    }

    @Test
    fun colorsRoundTripThroughSrgb() {
        val color = Color(0xFF7250CF)
        val motion = color.toMotionColor()
        assertEquals(0x72 / 255.0, motion.red, 1e-6)
        assertEquals(1.0, motion.alpha, 0.0)
        assertEquals(color, motion.toComposeColor())
    }
}
