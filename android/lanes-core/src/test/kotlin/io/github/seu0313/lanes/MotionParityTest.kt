package io.github.seu0313.lanes

import com.google.gson.JsonElement
import com.google.gson.JsonParser
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class MotionParityTest {
    @Test
    fun sharedArrivalDocumentCompilesForAllDemoBindings() {
        val document = File("arrival.lanes.json").bufferedReader().use { MotionDocument.load(it) }
        val demoTargets = setOf("card", "badge", "title", "detail", "action")
        assertEquals(demoTargets, document.compile().targetChannels.keys)

        val reduced = document.compile(reducedMotion = true)
        assertEquals(demoTargets.associateWith { setOf(MotionChannel.Opacity) }, reduced.targetChannels)
        val sampler = reduced.resolve()
        val initial = mapOf(MotionChannel.Opacity to MotionValue.Scalar(0.0))
        val final = mapOf(MotionChannel.Opacity to MotionValue.Scalar(1.0))
        assertEquals(demoTargets.associateWith { initial }, sampler.sample(0.0))
        assertEquals(demoTargets.associateWith { final }, sampler.sample(reduced.duration))
    }

    @Test
    fun samplesMatchSharedFixtureInBothBranches() {
        val document = File("parity.lanes.json").bufferedReader().use { MotionDocument.load(it) }
        val cases = File("parity.expected.json").bufferedReader().use { reader ->
            JsonParser.parseReader(reader).asJsonObject.getAsJsonArray("cases")
        }
        assertEquals(setOf(false, true), cases.map { it.asJsonObject["reducedMotion"].asBoolean }.toSet())

        for (entry in cases) {
            val case = entry.asJsonObject
            val reduced = case["reducedMotion"].asBoolean
            val schedule = document.compile(reducedMotion = reduced)
            assertEquals(case["duration"].asDouble, schedule.duration, epsilon)
            val baselines = poses(case["baselines"])
            val sampler = schedule.resolve(baselines)
            val clock = ParityClock()
            val playback = MotionPlayback(clock)
            var frame: MotionFrame = emptyMap()
            val outcomes = mutableListOf<MotionOutcome>()
            playback.prepare(
                schedule, captureBaseline = { id, _ -> baselines[id] },
                isTargetAvailable = { true }, applyFrame = { frame = it },
                completion = { outcomes.add(it) },
            )

            val samples = case.getAsJsonArray("samples").map { it.asJsonObject }
            for (sample in samples) {
                val time = sample["time"].asDouble
                val expected = poses(sample["targets"])
                val actual = sampler.sample(time)
                playback.seek(time)
                assertEquals(actual, frame)
                assertEquals("Targets at $time (reduced=$reduced)", expected.keys, actual.keys)
                for ((id, pose) in expected) {
                    val sampled = actual.getValue(id)
                    assertEquals("Channels for $id at $time (reduced=$reduced)", pose.keys, sampled.keys)
                    for ((channel, value) in pose) {
                        val context = "$id.${channel.property} at $time (reduced=$reduced)"
                        when (value) {
                            is MotionValue.Scalar ->
                                assertEquals(context, value.value, (sampled.getValue(channel) as MotionValue.Scalar).value, epsilon)
                            is MotionColor -> {
                                val color = sampled.getValue(channel) as MotionColor
                                assertEquals("$context.red", value.red, color.red, epsilon)
                                assertEquals("$context.green", value.green, color.green, epsilon)
                                assertEquals("$context.blue", value.blue, color.blue, epsilon)
                                assertEquals("$context.alpha", value.alpha, color.alpha, epsilon)
                            }
                        }
                    }
                }
            }
            assertFalse(playback.isRunning)
            playback.resume(MotionDirection.Backward)
            for (sample in samples.asReversed()) {
                val time = sample["time"].asDouble
                checkNotNull(clock.tick)(schedule.duration - time)
                assertEquals(sampler.sample(time), frame)
            }
            assertEquals(listOf(MotionOutcome.Finished), outcomes)
            assertEquals(0.0, playback.currentTime, 0.0)
        }
    }

    private class ParityClock : MotionClock {
        override val now = 0.0
        var tick: ((Double) -> Unit)? = null
        override fun start(tick: (Double) -> Unit) { this.tick = tick }
        override fun stop() { tick = null }
    }

    private fun poses(element: JsonElement): MotionFrame = element.asJsonObject.entrySet().associate { (id, pose) ->
        id to pose.asJsonObject.entrySet().associate { (property, value) ->
            val channel = MotionChannel.entries.single { it.property == property }
            channel to if (channel == MotionChannel.BackgroundColor) {
                val color = value.asJsonObject
                MotionColor(color["red"].asDouble, color["green"].asDouble, color["blue"].asDouble, color["alpha"].asDouble)
            } else {
                MotionValue.Scalar(value.asDouble)
            }
        }
    }

    private val epsilon = 1e-8
}
