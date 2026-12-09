package io.github.seu0313.lanes

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class TimelineDslTest {
    private val texts = listOf("title", "detail", "action")

    /** The shared Arrival timeline, declared in code. */
    private val arrival = LanesDocument(
        timeline = Timeline(
            playback = TimelinePlayback.Parallel,
            Lane(
                target = "card",
                motions = listOf(
                    Motion(MotionEasing.EaseOut, 0.18)
                        .translateY(from = 46, to = -12)
                        .scale(from = 0.82, to = 1.04)
                        .rotateX(from = 0.28, to = -0.08)
                        .opacity(from = 0, to = 1),
                    Motion(MotionEasing.Spring(dampingRatio = 0.68, stiffness = 160.0), 0.49)
                        .translateY(to = 0)
                        .scale(to = 1)
                        .rotateX(to = 0),
                ),
            ),
            Timeline(
                Timeline(
                    TimelinePlayback.Parallel,
                    (listOf("badge") + texts).map { id ->
                        Lane(target = id, motions = listOf(Motion(MotionEasing.Linear, 0.25).opacity(from = 0, to = 0)))
                    },
                ),
                Timeline(
                    TimelinePlayback.Stagger(0.1),
                    listOf(
                        Lane(
                            target = "badge",
                            motions = listOf(
                                Motion(MotionEasing.Spring(0.65, 180.0), 0.48)
                                    .scale(from = 0.56, to = 1)
                                    .translateY(from = 23, to = 0)
                                    .opacity(to = 1),
                            ),
                        ),
                    ) + texts.map { id ->
                        Lane(
                            target = id,
                            motions = listOf(
                                Motion(MotionEasing.Spring(0.76, 150.0), 0.51).translateY(from = 29, to = 0).opacity(to = 1),
                            ),
                        )
                    },
                ),
            ),
        ),
        reducedMotion = Timeline(
            TimelinePlayback.Parallel,
            (listOf("card", "badge") + texts).map { id ->
                Lane(target = id, motions = listOf(Motion(MotionEasing.EaseOut, 0.2).opacity(from = 0, to = 1)))
            },
        ),
    )

    @Test
    fun declaredArrivalSamplesLikeTheSharedDocument() {
        val loaded = File("arrival.lanes.json").bufferedReader().use { LanesDocument.load(it) }
        assertSameSamples(loaded, arrival, listOf(false, true))
    }

    @Test
    fun repeatingLaneSamplesLikeItsJson() {
        val declared = LanesDocument(
            Lane(
                target = "dot",
                playCount = 3,
                motions = listOf(
                    Motion(MotionEasing.Linear, 0.25).translateY(to = -8).opacity(from = 0, to = 1),
                    Motion(MotionEasing.Linear, 0.0625),
                ),
            ),
        )
        val loaded = LanesDocument.load("""
            {"version":1,"nodes":[{"type":"lane","target":"dot","playCount":3,"steps":[
              {"duration":0.25,"effects":[{"property":"translateY","to":-8},{"property":"opacity","from":0,"to":1}]},
              {"duration":0.0625,"effects":[]}
            ]}]}
        """.trimIndent())
        assertSameSamples(loaded, declared, listOf(false))
        assertEquals(listOf(0.0, 0.3125, 0.625), declared.compile().intervals.map { it.start })
        val sampler = declared.compile().resolve(mapOf("dot" to mapOf(MotionChannel.TranslateY to MotionValue.Scalar(2.0))))
        // An exact iteration boundary restarts from the value before the lane, and the last value holds.
        assertEquals(MotionValue.Scalar(2.0), sampler.sample(0.625).getValue("dot").getValue(MotionChannel.TranslateY))
        assertEquals(MotionValue.Scalar(-5.5), sampler.sample(0.5).getValue("dot").getValue(MotionChannel.TranslateY))
        assertEquals(MotionValue.Scalar(-8.0), sampler.sample(2.0).getValue("dot").getValue(MotionChannel.TranslateY))
    }

    @Test
    fun readmeExampleMatchesTheSwiftDuration() {
        val document = LanesDocument(
            Timeline(
                Lane(
                    target = "icon",
                    motions = listOf(
                        Motion(MotionEasing.EaseOut, 0.16).translateY(to = -18).scale(to = 1.1),
                        Motion(MotionEasing.Spring(0.68, 220.0), 0.36).translateY(to = 0).scale(to = 1),
                    ),
                ),
                Timeline(
                    TimelinePlayback.Stagger(0.08),
                    Lane(target = "title", motions = listOf(Motion().translateY(from = 16, to = 0).opacity(from = 0, to = 1))),
                    Lane(target = "detail", motions = listOf(Motion().translateY(from = 16, to = 0).opacity(from = 0, to = 1))),
                ),
            ),
        )
        assertEquals(0.9, document.compile().duration, 1e-9)
    }

    @Test
    fun androidReadmeExampleIsValid() {
        val texts = listOf("title", "detail", "action")

        val arrival = LanesDocument(
            timeline = Timeline(
                playback = TimelinePlayback.Parallel,
                Lane(
                    target = "card",
                    motions = listOf(
                        Motion(MotionEasing.EaseOut, 0.18).translateY(from = 46, to = -12).opacity(from = 0, to = 1),
                        Motion(MotionEasing.Spring(dampingRatio = 0.68, stiffness = 160.0), 0.49).translateY(to = 0),
                    ),
                ),
                Timeline(
                    TimelinePlayback.Stagger(0.1),
                    texts.map { id ->
                        Lane(target = id, motions = listOf(Motion(duration = 0.51).translateY(from = 29, to = 0).opacity(from = 0, to = 1)))
                    },
                ),
                Lane(
                    target = "badge",
                    playCount = 2,
                    motions = listOf(
                        Motion(MotionEasing.EaseOut, 0.2).translateY(to = -6),
                        Motion(MotionEasing.EaseIn, 0.2).translateY(to = 0),
                    ),
                ),
            ),
            reducedMotion = Timeline(
                TimelinePlayback.Parallel,
                (listOf("card", "badge") + texts).map { id -> Lane(target = id, motions = listOf(Motion(duration = 0.2).opacity(from = 0, to = 1))) },
            ),
        )
        assertEquals(setOf("card", "title", "detail", "action", "badge"), arrival.compile().targetChannels.keys)
        assertEquals(0.8, arrival.compile().intervals.last { it.target == "badge" }.end, 1e-9)
    }

    @Test
    fun motionsAreImmutableAndOmittedReducedMotionPlaysTheStandardTimeline() {
        val base = Motion(duration = 1.0)
        base.opacity(to = 1)
        assertEquals(emptyList<Effect>(), base.effects)
        val document = LanesDocument(Lane(target = "card", motions = listOf(Motion().opacity(to = 0.5))))
        assertEquals(document.compile(false).intervals, document.compile(true).intervals)
        assertEquals(0.3, document.compile().duration, 0.0)
    }

    @Test
    fun invalidDeclarationsFailLikeInvalidDocuments() {
        assertThrows(MotionException::class.java) { LanesDocument(Lane(target = "", motions = listOf(Motion()))) }
        assertThrows(MotionException::class.java) { LanesDocument(Lane(target = "card", motions = listOf(Motion(duration = 0.0)))) }
        assertThrows(MotionException::class.java) { LanesDocument(Lane(target = "card", motions = listOf(Motion().opacity(to = 1.5)))) }
        assertThrows(MotionException::class.java) { LanesDocument(Lane(target = "card", playCount = 0, motions = listOf(Motion()))) }
        assertThrows(MotionException::class.java) { LanesDocument(Timeline(TimelinePlayback.Stagger(-1.0))) }
        assertThrows(MotionException::class.java) {
            LanesDocument(
                Timeline(
                    TimelinePlayback.Parallel,
                    Lane(target = "card", motions = listOf(Motion().scale(to = 2))),
                    Lane(target = "card", motions = listOf(Motion().scaleY(to = 1))),
                ),
            )
        }
        assertThrows(MotionException::class.java) {
            LanesDocument(
                Lane(target = "card", motions = listOf(Motion())),
                reducedMotion = Lane(target = "card", motions = listOf(Motion(duration = -1.0))),
            )
        }
        assertThrows(MotionException::class.java) {
            LanesDocument.load("""{"version":1,"nodes":[{"type":"lane","target":"a","playCount":1.5,"steps":[]}]}""")
        }
    }

    private fun assertSameSamples(expected: LanesDocument, actual: LanesDocument, branches: List<Boolean>) {
        for (reducedMotion in branches) {
            val want = expected.compile(reducedMotion)
            val got = actual.compile(reducedMotion)
            assertEquals(want.duration, got.duration, 0.0)
            assertEquals(want.targetChannels, got.targetChannels)
            assertEquals(want.intervals, got.intervals)
            val wantSampler = want.resolve()
            val gotSampler = got.resolve()
            for (index in -2..200) {
                val time = index / 100.0
                assertEquals("t=$time reduced=$reducedMotion", wantSampler.sample(time), gotSampler.sample(time))
            }
        }
    }
}
