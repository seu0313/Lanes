package io.github.seu0313.lanes.demo

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.center
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import io.github.seu0313.lanes.LanesDocument
import io.github.seu0313.lanes.compose.ComposeTimeline
import io.github.seu0313.lanes.compose.laneTarget
import io.github.seu0313.lanes.compose.rememberTimeline

/** Plays the shared Arrival timeline on Compose layouts with the same controls as the View demo. */
class ComposeArrivalActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val document = assets.open("arrival.lanes.json").bufferedReader().use { LanesDocument.load(it) }
        setContent {
            MaterialTheme(colorScheme = darkColorScheme(primary = Color(0xFFD7BEFF))) {
                ArrivalScreen(document, onShowViews = ::finish)
            }
        }
    }
}

@Composable
private fun ArrivalScreen(document: LanesDocument, onShowViews: () -> Unit) {
    val timeline = rememberTimeline(document)
    // Saves the playhead so a configuration change seeks back instead of replaying.
    val restoredTime = rememberSaveable(saver = Saver({ timeline.currentTime }, { it })) { -1.0 }
    LaunchedEffect(timeline) {
        // Targets attach when the first composition is applied. Wait one frame so layout is ready.
        withFrameNanos { }
        if (restoredTime < 0.0) timeline.forward.play() else timeline.seek(restoredTime)
    }

    Box(
        Modifier
            .fillMaxSize()
            .background(Color(0xFF151126))
            .safeDrawingPadding()
            .verticalScroll(rememberScrollState()),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier
                .widthIn(max = 380.dp)
                .padding(horizontal = 24.dp, vertical = 32.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            TextButton(onClick = onShowViews) {
                Text(stringResource(R.string.show_views), color = Color(0xFFD4B7FF))
            }
            PlaybackPanel(timeline)
            Spacer(Modifier.height(24.dp))
            ArrivalCard(Modifier.laneTarget("card", timeline))
            Spacer(Modifier.height(30.dp))
            Badge(Modifier.laneTarget("badge", timeline))
            Spacer(Modifier.height(15.dp))
            Text(
                stringResource(R.string.arrival_title),
                Modifier.fillMaxWidth().laneTarget("title", timeline),
                color = Color(0xFFF9F5FF),
                fontSize = 30.sp,
                fontWeight = FontWeight.Medium,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(9.dp))
            Text(
                stringResource(R.string.arrival_detail),
                Modifier.fillMaxWidth().laneTarget("detail", timeline),
                color = Color(0xFFC7BCDE),
                fontSize = 16.sp,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(30.dp))
            ReplayButton(timeline)
        }
    }
}

@Composable
private fun ReplayButton(timeline: ComposeTimeline) {
    // Reading the playhead here keeps per-frame recomposition inside this button.
    val finished = !timeline.isPlaying && timeline.currentTime == timeline.duration
    Button(
        onClick = { timeline.replay() },
        modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp).laneTarget("action", timeline),
        enabled = finished,
        shape = RoundedCornerShape(14.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = Color(0xFFD7BEFF),
            contentColor = Color(0xFF21133A),
            disabledContainerColor = Color(0xFFD7BEFF),
            disabledContentColor = Color(0xFF21133A),
        ),
    ) {
        Text(stringResource(R.string.replay), fontSize = 16.sp, fontWeight = FontWeight.Medium)
    }
}

private fun ComposeTimeline.replay() {
    pause()
    seek(0.0)
    forward.play()
}

@Composable
private fun PlaybackPanel(timeline: ComposeTimeline) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Color(0xFF211733))
            .border(1.dp, Color(0xFF4B3B64), RoundedCornerShape(16.dp))
            .padding(start = 14.dp, top = 14.dp, end = 14.dp, bottom = 10.dp),
    ) {
        Text(stringResource(R.string.lanes_title), color = Color(0xFFF9F5FF), fontSize = 16.sp, fontWeight = FontWeight.Medium)
        Text(
            stringResource(R.string.lanes_explanation),
            Modifier.padding(top = 5.dp),
            color = Color(0xFFB9A9CF),
            fontSize = 12.5.sp,
            lineHeight = 17.sp,
        )
        LaneChart(timeline, Modifier.padding(top = 14.dp))
        val context = LocalContext.current
        Text(
            laneCaption(context, timeline.intervals, timeline.duration, timeline.currentTime),
            Modifier.fillMaxWidth().padding(top = 10.dp).clearAndSetSemantics { },
            color = Color(0xFFE8DCFF),
            fontSize = 12.sp,
            fontFamily = FontFamily.Monospace,
            minLines = 2,
        )
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            PlaybackButton(R.string.replay, Modifier.weight(1f)) { timeline.replay() }
            PlaybackButton(R.string.play_backward, Modifier.weight(1f)) { timeline.backward.play() }
            PlaybackButton(R.string.pause_playback, Modifier.weight(1f), enabled = timeline.isPlaying) {
                timeline.pause()
            }
            PlaybackButton(R.string.play_forward, Modifier.weight(1f)) { timeline.forward.play() }
        }
        val position = stringResource(R.string.playback_position)
        val duration = timeline.duration
        Slider(
            value = if (duration > 0.0) (timeline.currentTime / duration).toFloat() else 0f,
            onValueChange = { timeline.seek(duration * it) },
            modifier = Modifier.fillMaxWidth().height(48.dp).semantics { contentDescription = position },
        )
        Text(
            stringResource(R.string.playback_time, timeline.currentTime, duration),
            Modifier.fillMaxWidth().padding(horizontal = 8.dp),
            color = Color(0xFFD5C5ED),
            fontSize = 12.sp,
            textAlign = TextAlign.End,
        )
    }
}

@Composable
private fun LaneChart(timeline: ComposeTimeline, modifier: Modifier = Modifier) {
    val rows = remember(timeline) { laneRows(timeline.intervals) }
    val measurer = rememberTextMeasurer()
    val style = TextStyle(color = Color(LaneColors.Label), fontSize = 11.5.sp, fontFamily = FontFamily.Monospace)
    val rowHeight = 11.dp
    val rowGap = 6.dp
    Canvas(
        modifier
            .fillMaxWidth()
            .height(rowHeight * rows.size + rowGap * (rows.size - 1).coerceAtLeast(0) + 4.dp)
            .clearAndSetSemantics { },
    ) {
        // Reading currentTime here redraws the chart each frame without recomposing the screen.
        val time = timeline.currentTime
        val duration = timeline.duration
        val left = 64.dp.toPx()
        val width = (size.width - left).coerceAtLeast(0f)
        val height = rowHeight.toPx()
        val radius = CornerRadius(height / 2)
        fun x(seconds: Double) = left + if (duration > 0) (seconds / duration).toFloat() * width else 0f

        rows.forEachIndexed { index, (target, intervals) ->
            val top = 2.dp.toPx() + index * (height + rowGap.toPx())
            val text = measurer.measure(target, style)
            drawText(text, topLeft = Offset(0f, top + (height - text.size.height) / 2))
            drawRoundRect(Color(LaneColors.Track), Offset(left, top), Size(width, height), radius)
            for (interval in intervals) {
                val active = time >= interval.start && time < interval.end
                drawRoundRect(
                    Color(if (active) LaneColors.ActiveBar else LaneColors.Bar),
                    Offset(x(interval.start), top),
                    Size(x(interval.end) - x(interval.start), height),
                    radius,
                )
            }
        }
        val playhead = x(time.coerceIn(0.0, duration))
        drawRoundRect(
            Color(LaneColors.Playhead),
            Offset(playhead - 1.dp.toPx(), 0f),
            Size(2.dp.toPx(), size.height),
            CornerRadius(1.dp.toPx()),
        )
    }
}

@Composable
private fun PlaybackButton(text: Int, modifier: Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    TextButton(onClick = onClick, modifier = modifier.heightIn(min = 48.dp), enabled = enabled) {
        Text(stringResource(text), fontSize = 11.sp, maxLines = 1)
    }
}

@Composable
private fun ArrivalCard(modifier: Modifier) {
    val shape = RoundedCornerShape(22.dp)
    // laneTarget comes first so the transform also applies to the clip, fill, and border.
    Column(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(Color(0xFF2B2144))
            .border(1.dp, Color(0xFF4A386A), shape),
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(7.dp)
                .background(Brush.horizontalGradient(listOf(Color(0xFF7250CF), Color(0xFFD3B9FF)))),
        )
        Column(Modifier.padding(start = 23.dp, top = 19.dp, end = 23.dp, bottom = 18.dp)) {
            Text(
                stringResource(R.string.card_label),
                color = Color(0xFFD4B7FF),
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                letterSpacing = 0.23.em,
            )
            Spacer(Modifier.height(6.dp))
            Text(
                stringResource(R.string.destination),
                color = Color(0xFFFAF6FF),
                fontSize = 46.sp,
                fontWeight = FontWeight.Medium,
            )
        }
        Canvas(Modifier.fillMaxWidth().height(2.dp)) {
            val inset = 23.dp.toPx()
            var x = inset
            while (x < size.width - inset) {
                drawRoundRect(
                    Color(0xFF6C548A),
                    topLeft = Offset(x, 0f),
                    size = Size(4.dp.toPx(), size.height),
                    cornerRadius = CornerRadius(1.dp.toPx()),
                )
                x += 9.dp.toPx()
            }
        }
        Spacer(Modifier.height(22.dp))
    }
}

@Composable
private fun Badge(modifier: Modifier) {
    val shape = RoundedCornerShape(26.dp)
    Canvas(
        modifier
            .size(52.dp)
            .clip(shape)
            .background(Color(0xFF452877))
            .border(1.dp, Color(0xFF8B60D5), shape),
    ) {
        val stroke = 2.dp.toPx()
        val center = size.center
        val check = listOf(-7, 0, -2, 5, 8, -5).map { it.dp.toPx() }
        drawLine(Color(0xFFEDDDFF), center + Offset(check[0], check[1]), center + Offset(check[2], check[3]), stroke, StrokeCap.Round)
        drawLine(Color(0xFFEDDDFF), center + Offset(check[2], check[3]), center + Offset(check[4], check[5]), stroke, StrokeCap.Round)
    }
}
