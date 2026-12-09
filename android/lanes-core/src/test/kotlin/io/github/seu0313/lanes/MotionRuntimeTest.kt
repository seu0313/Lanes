package io.github.seu0313.lanes

import kotlin.math.cos
import kotlin.math.sin
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class MotionRuntimeTest {
    @Test
    fun loadRejectsInvalidDocumentAndInactiveReducedBranch() {
        for (invalid in listOf(
            """{"version":0,"nodes":[]}""",
            """{"version":"1","nodes":[]}""",
            """{"version":1,"nodes":[]} true""",
            """{"version":1,"nodes":[],"reducedMotionNodes":[{"type":"stagger","delay":-0.1,"children":[]}]}""",
            lane("""{"duration":0,"effects":[]}"""),
            lane("""{"duration":1,"effects":[{"property":"opacity","to":1.1}]}"""),
            lane("""{"duration":1,"effects":[{"property":"translateZ","to":"7"}]}"""),
            lane("""{"duration":1,"easing":{"type":"cubicBezier","x1":-1,"y1":0,"x2":1,"y2":1},"effects":[]}"""),
            lane("""{"duration":1,"easing":{"type":"spring","dampingRatio":1,"stiffness":0},"effects":[]}"""),
            lane("""{"duration":1,"effects":[{"property":"scale","to":1},{"property":"scaleY","to":2}]}"""),
        )) {
            assertThrows(invalid, MotionException::class.java) { LanesDocument.load(invalid) }
        }
    }

    @Test
    fun nullOptionalsDefaultsEmptyFallbackAndAdjacentWrites() {
        val document = LanesDocument.load("""
            {"version":1,"reducedMotionNodes":null,"unused":{},"nodes":[
              {"type":"lane","target":"card","steps":[
                {"duration":0.5,"effects":[{"property":"opacity","to":0.5,"from":null}],"easing":null},
                {"duration":0.25,"effects":[]},
                {"duration":0.5,"effects":[{"property":"opacity","to":0.25}]},
                {"duration":0.5,"effects":[{"property":"opacity","from":0.75,"to":1}]}
              ]}
            ]}
        """.trimIndent())
        val schedule = document.compile(reducedMotion = true)
        val sampler = schedule.resolve()
        assertEquals(1.75, schedule.duration, 0.0)
        assertEquals(1.0, sampler.sample(-1.0).opacity(), 0.0)
        assertEquals(0.75, sampler.sample(0.25).opacity(), 0.0)
        assertEquals(0.5, sampler.sample(0.6).opacity(), 0.0)
        assertEquals(0.375, sampler.sample(1.0).opacity(), 0.0)
        assertEquals(0.75, sampler.sample(1.25).opacity(), 0.0)
        assertEquals(1.0, sampler.sample(2.0).opacity(), 0.0)
        assertEquals(0.0, LanesDocument.load("""{"version":1,"nodes":[],"reducedMotionNodes":[]}""")
            .compile(reducedMotion = true).duration, 0.0)
        assertThrows(MotionException::class.java) {
            schedule.resolve(mapOf("card" to mapOf(MotionChannel.Opacity to MotionColor.Clear)))
        }
    }

    @Test
    fun overshootRoundsOnlyAfterAddingAndClampsOverflow() {
        val delta = Math.scalb(1.0, -27)
        val nearZero = MotionValue.Scalar(-1.0).interpolate(
            MotionValue.Scalar(-delta), 1.0 + delta, MotionChannel.TranslateX,
        )
        assertEquals(MotionValue.Scalar(-Math.scalb(1.0, -54)), nearZero)

        val beyondRange = MotionValue.Scalar(-Double.MAX_VALUE).interpolate(
            MotionValue.Scalar(Double.MAX_VALUE), 1.5, MotionChannel.TranslateX,
        )
        assertEquals(MotionValue.Scalar(Double.MAX_VALUE), beyondRange)
    }

    @Test
    fun playbackCapturesOnceAndSamplesMonotonicallyAcrossIterations() {
        val clock = TestClock()
        val playback = MotionPlayback(clock)
        val schedule = opacitySchedule()
        val frames = mutableListOf<Double>()
        val outcomes = mutableListOf<MotionOutcome>()
        var captures = 0

        playback.play(
            schedule, MotionRepeat.Count(2),
            captureBaseline = { _, channels ->
                captures++
                assertEquals(setOf(MotionChannel.Opacity), channels)
                mapOf(MotionChannel.Opacity to MotionValue.Scalar(0.25))
            },
            isTargetAvailable = { true },
            applyFrame = { frames.add(it.opacity()) },
            completion = {
                assertFalse(playback.isRunning)
                assertEquals(null, clock.tick)
                outcomes.add(it)
            },
        )
        val staleTick = checkNotNull(clock.tick)
        for (time in listOf(10.5, 10.25, Double.NaN, 11.0, 11.5, 30.0)) staleTick(time)
        staleTick(31.0)
        assertEquals(1, captures)
        assertEquals(listOf(0.25, 0.625, 0.625, 0.25, 0.625, 1.0), frames)
        assertEquals(listOf(MotionOutcome.Finished), outcomes)
    }

    @Test
    fun cancellationTargetLossAndMissingTargetsPreserveLastFrame() {
        val clock = TestClock()
        val playback = MotionPlayback(clock)
        val frames = mutableListOf<Double>()
        val outcomes = mutableListOf<MotionOutcome>()
        var available = true
        fun play() = playback.play(
            opacitySchedule(), MotionRepeat.Forever, { _, _ -> emptyMap() }, { available },
            { frames.add(it.opacity()) }, { outcomes.add(it) },
        )
        play()
        assertThrows(MotionException::class.java) { play() }
        clock.tick?.invoke(10.25)
        playback.cancel()
        assertEquals(listOf(MotionOutcome.Cancelled), outcomes)
        assertEquals(listOf(1.0, 1.0), frames)
        play()
        available = false
        clock.tick?.invoke(10.75)
        assertEquals(listOf(MotionOutcome.Cancelled, MotionOutcome.TargetLost), outcomes)
        assertEquals(3, frames.size)
        assertFalse(playback.isRunning)
        assertThrows(MotionException::class.java) { play() }
        assertEquals(3, frames.size)
    }

    @Test
    fun allWaitsFinishSynchronously() {
        val playback = MotionPlayback(TestClock())
        val schedule = LanesDocument.load(lane("""{"duration":2,"effects":[]}""")).compile()
        var outcome: MotionOutcome? = null
        playback.play(schedule, captureBaseline = { _, _ -> error("No baseline requested") },
            isTargetAvailable = { error("No targets requested") }, applyFrame = { error("No frames applied") },
            completion = { outcome = it })
        assertEquals(2.0, schedule.duration, 0.0)
        assertEquals(MotionOutcome.Finished, outcome)
    }

    @Test
    fun directPlaybackPausesAndSwitchesDirectionWithoutRecapturing() {
        val clock = TestClock()
        val playback = MotionPlayback(clock)
        val frames = mutableListOf<Double>()
        val outcomes = mutableListOf<MotionOutcome>()
        var captures = 0
        playback.prepare(
            opacitySchedule(), captureBaseline = { _, _ ->
                captures++
                mapOf(MotionChannel.Opacity to MotionValue.Scalar(0.25))
            },
            isTargetAvailable = { true },
            applyFrame = { frames.add(it.opacity()) },
            completion = { outcomes.add(it) },
        )
        playback.seek(0.5)
        assertEquals(0.625, frames.last(), 0.0)
        playback.resume()
        val stale = checkNotNull(clock.tick)
        stale(10.25)
        playback.pause()
        assertFalse(playback.isRunning)
        assertEquals(null, clock.tick)
        assertEquals(0.75, playback.currentTime, 0.0)

        clock.now = 11.0
        playback.resume(MotionDirection.Backward)
        stale(12.0)
        assertEquals(0.75, playback.currentTime, 0.0)
        clock.tick?.invoke(11.5)
        assertEquals(0.4375, frames.last(), 0.0)
        clock.now = 12.0
        playback.resume()
        clock.tick?.invoke(13.0)
        assertEquals(1.0, frames.last(), 0.0)
        assertEquals(1, captures)
        assertEquals(listOf(MotionOutcome.Finished), outcomes)
    }

    @Test
    fun projectionMatchesPointTransformedInOrderAndHidesClippedPlane() {
        val width = 300.0
        val height = 160.0
        val ax = 0.31
        val ay = -0.43
        val az = 0.28
        val pose = mapOf(
            MotionChannel.RotateX to MotionValue.Scalar(ax),
            MotionChannel.RotateY to MotionValue.Scalar(ay),
            MotionChannel.RotateZ to MotionValue.Scalar(az),
            MotionChannel.ScaleX to MotionValue.Scalar(1.2),
            MotionChannel.ScaleY to MotionValue.Scalar(0.8),
            MotionChannel.ScaleZ to MotionValue.Scalar(1.5),
            MotionChannel.TranslateX to MotionValue.Scalar(18.0),
            MotionChannel.TranslateY to MotionValue.Scalar(-12.0),
            MotionChannel.TranslateZ to MotionValue.Scalar(180.0),
        )
        val projection = MotionProjection.project(pose, width, height)
        assertTrue(projection.isVisible)
        for ((x, y) in listOf(0.0 to 0.0, width to height, 100.0 to 45.0, width / 2 to height / 2)) {
            val x1 = x - width / 2
            val y1 = (y - height / 2) * cos(ax)
            val z1 = (y - height / 2) * sin(ax)
            val x2 = x1 * cos(ay) + z1 * sin(ay)
            val z2 = -x1 * sin(ay) + z1 * cos(ay)
            val x3 = (x2 * cos(az) - y1 * sin(az)) * 1.2 + 18.0
            val y3 = (x2 * sin(az) + y1 * cos(az)) * 0.8 - 12.0
            val w = 1 - (z2 * 1.5 + 180.0) / 800.0
            val projectedW = x * projection.wx + y * projection.wy + projection.wOffset
            assertEquals(x3 / w + width / 2, (x * projection.xx + y * projection.xy + projection.xOffset) / projectedW, 1e-8)
            assertEquals(y3 / w + height / 2, (x * projection.yx + y * projection.yy + projection.yOffset) / projectedW, 1e-8)
        }
        assertFalse(MotionProjection.project(pose + (MotionChannel.TranslateZ to MotionValue.Scalar(790.0)), width, height).isVisible)
    }


    @Test
    fun intervalsGroupStepPropertiesByTargetInTimelineOrder() {
        val schedule = LanesDocument.load("""
            {"version":1,"nodes":[
              {"type":"lane","target":"card","steps":[
                {"duration":0.4,"effects":[{"property":"translateY","from":40,"to":0},{"property":"opacity","from":0,"to":1}]},
                {"duration":0.1,"effects":[]},
                {"duration":0.2,"effects":[{"property":"scale","to":1.05}]}
              ]},
              {"type":"stagger","delay":0.1,"children":[
                {"type":"lane","target":"title","steps":[{"duration":0.3,"effects":[{"property":"opacity","to":1}]}]},
                {"type":"lane","target":"card","steps":[{"duration":0.25,"effects":[{"property":"rotateZ","to":0.1}]}]}
              ]}
            ]}
        """.trimIndent()).compile()
        val expected = listOf(
            MotionInterval("card", 0.0, 0.4, listOf("translateY", "opacity")),
            MotionInterval("card", 0.5, 0.7, listOf("scaleX", "scaleY", "scaleZ")),
            MotionInterval("card", 0.8, 1.05, listOf("rotateZ")),
            MotionInterval("title", 0.7, 1.0, listOf("opacity")),
        )
        val actual = schedule.intervals
        assertEquals(expected.map { it.target to it.properties }, actual.map { it.target to it.properties })
        for ((want, got) in expected.zip(actual)) {
            assertEquals(want.start, got.start, 1e-9)
            assertEquals(want.end, got.end, 1e-9)
        }
    }

    private fun MotionFrame.opacity(): Double =
        (getValue("card").getValue(MotionChannel.Opacity) as MotionValue.Scalar).value

    private fun opacitySchedule() =
        LanesDocument.load(lane("""{"duration":1,"effects":[{"property":"opacity","to":1}]}""")).compile()

    private fun lane(step: String) =
        """{"version":1,"nodes":[{"type":"lane","target":"card","steps":[$step]}]}"""

    private class TestClock : MotionClock {
        override var now = 10.0
        var tick: ((Double) -> Unit)? = null
        override fun start(tick: (Double) -> Unit) {
            this.tick = tick
        }
        override fun stop() {
            tick = null
        }
    }
}
