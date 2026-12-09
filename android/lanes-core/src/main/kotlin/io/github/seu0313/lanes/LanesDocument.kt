package io.github.seu0313.lanes

import com.google.gson.GsonBuilder
import com.google.gson.JsonElement
import com.google.gson.JsonObject
import com.google.gson.JsonParseException
import com.google.gson.Strictness
import java.io.Reader
import java.io.StringReader

/** A version 1 portable timeline. Time is measured in seconds and rotation in radians. */
class LanesDocument private constructor(
    private val standard: MotionSchedule,
    private val reduced: MotionSchedule?,
) {
    fun compile(reducedMotion: Boolean = false): MotionSchedule =
        if (reducedMotion) reduced ?: standard else standard

    companion object {
        private val json = GsonBuilder().setStrictness(Strictness.STRICT).create()

        /** Compiles both branches so a declared timeline fails as early as a loaded one. */
        internal fun of(nodes: List<Node>, reducedNodes: List<Node>?): LanesDocument =
            LanesDocument(MotionSchedule.compile(nodes), reducedNodes?.let(MotionSchedule::compile))

        fun load(source: String): LanesDocument = load(StringReader(source))

        /** Reads a document without closing the reader. */
        fun load(source: Reader): LanesDocument {
            val root = try {
                json.fromJson(source, JsonElement::class.java)
            } catch (error: JsonParseException) {
                throw MotionException("Invalid motion JSON", error)
            }
            if (root == null || !root.isJsonObject) throw MotionException("Expected a motion document object")
            val document = root.asJsonObject
            val version = numberAt(document["version"], "version")
            if (version != 1.0) invalid("version", "unsupported value $version")
            val reader = LanesDocumentReader()
            return of(
                reader.readNodes(document["nodes"], "nodes"),
                document.optional("reducedMotionNodes")?.let { reader.readNodes(it, "reducedMotionNodes") },
            )
        }
    }
}

class MotionException(message: String, cause: Throwable? = null) : IllegalArgumentException(message, cause)

internal sealed interface Node {
    data class Lane(val target: String, val steps: List<Step>, val playCount: Int = 1) : Node
    data class Serial(val children: List<Node>) : Node
    data class Stagger(val delay: Double, val children: List<Node>) : Node
}

internal data class Step(val duration: Double, val easing: Easing, val effects: List<Effect>)
internal data class Effect(val channels: List<MotionChannel>, val from: MotionValue?, val to: MotionValue)

private class LanesDocumentReader {
    fun readNodes(value: JsonElement?, path: String): List<Node> =
        array(value, path, ::readNode)

    private fun readNode(value: JsonElement?, path: String): Node {
        val node = objectAt(value, path)
        return when (val type = stringAt(node["type"], "$path.type")) {
            "lane" -> {
                val target = stringAt(node["target"], "$path.target")
                if (target.isEmpty()) invalid("$path.target", "must be nonempty")
                val playCount = node.optional("playCount")?.let { value ->
                    val count = numberAt(value, "$path.playCount")
                    if (count < 1.0 || count > Int.MAX_VALUE || count % 1.0 != 0.0) {
                        invalid("$path.playCount", "must be a positive integer")
                    }
                    count.toInt()
                } ?: 1
                Node.Lane(target, array(node["steps"], "$path.steps", ::readStep), playCount)
            }
            "serial" -> Node.Serial(readNodes(node["children"], "$path.children"))
            "parallel" -> Node.Stagger(0.0, readNodes(node["children"], "$path.children"))
            "stagger" -> Node.Stagger(
                numberAt(node["delay"], "$path.delay"),
                readNodes(node["children"], "$path.children"),
            )
            else -> invalid("$path.type", "unknown node type '$type'")
        }
    }

    private fun readStep(value: JsonElement?, path: String): Step {
        val step = objectAt(value, path)
        return Step(
            numberAt(step["duration"], "$path.duration"),
            step.optional("easing")?.let { readEasing(it, "$path.easing") } ?: Easing.Linear,
            array(step["effects"], "$path.effects", ::readEffect),
        )
    }

    private fun readEasing(value: JsonElement, path: String): Easing {
        val easing = objectAt(value, path)
        return when (val type = stringAt(easing["type"], "$path.type")) {
            "linear" -> MotionEasing.Linear.toEasing()
            "ease" -> MotionEasing.Ease.toEasing()
            "easeIn" -> MotionEasing.EaseIn.toEasing()
            "easeOut" -> MotionEasing.EaseOut.toEasing()
            "easeInOut" -> MotionEasing.EaseInOut.toEasing()
            "cubicBezier" -> Easing.Bezier(
                numberAt(easing["x1"], "$path.x1"),
                numberAt(easing["y1"], "$path.y1"),
                numberAt(easing["x2"], "$path.x2"),
                numberAt(easing["y2"], "$path.y2"),
            )
            "spring" -> Easing.Spring(
                numberAt(easing["dampingRatio"], "$path.dampingRatio"),
                numberAt(easing["stiffness"], "$path.stiffness"),
            )
            else -> invalid("$path.type", "unknown easing type '$type'")
        }
    }

    private fun readEffect(value: JsonElement?, path: String): Effect {
        val effect = objectAt(value, path)
        val property = stringAt(effect["property"], "$path.property")
        val channels = if (property == "scale") {
            listOf(MotionChannel.ScaleX, MotionChannel.ScaleY, MotionChannel.ScaleZ)
        } else {
            listOf(MotionChannel.entries.firstOrNull { it.property == property }
                ?: invalid("$path.property", "unknown property '$property'"))
        }
        val channel = channels.first()
        return Effect(
            channels,
            effect.optional("from")?.let { readValue(it, channel, "$path.from") },
            readValue(effect["to"], channel, "$path.to"),
        )
    }

    private fun readValue(value: JsonElement?, channel: MotionChannel, path: String): MotionValue {
        if (channel != MotionChannel.BackgroundColor) return MotionValue.Scalar(numberAt(value, path))
        val color = objectAt(value, path)
        return MotionColor(
            numberAt(color["red"], "$path.red"),
            numberAt(color["green"], "$path.green"),
            numberAt(color["blue"], "$path.blue"),
            numberAt(color["alpha"], "$path.alpha"),
        )
    }
}

private fun JsonObject.optional(key: String): JsonElement? = get(key)?.takeUnless { it.isJsonNull }

private fun objectAt(value: JsonElement?, path: String): JsonObject {
    if (value?.isJsonObject != true) invalid(path, "expected an object")
    return value.asJsonObject
}

private fun stringAt(value: JsonElement?, path: String): String {
    if (value?.isJsonPrimitive != true || !value.asJsonPrimitive.isString) invalid(path, "expected a string")
    return value.asString
}

private fun numberAt(value: JsonElement?, path: String): Double {
    if (value?.isJsonPrimitive != true || !value.asJsonPrimitive.isNumber) invalid(path, "expected a number")
    val number = value.asDouble
    if (!number.isFinite()) invalid(path, "expected a finite number")
    return number
}

private fun <T> array(value: JsonElement?, path: String, read: (JsonElement, String) -> T): List<T> {
    if (value?.isJsonArray != true) invalid(path, "expected an array")
    return value.asJsonArray.mapIndexed { index, item -> read(item, "$path[$index]") }
}

private fun invalid(path: String, problem: String): Nothing = throw MotionException("$path $problem")
