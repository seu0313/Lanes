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
import io.github.seu0313.lanes.MotionDocument
import io.github.seu0313.lanes.compose.ComposeMotionTimeline
import io.github.seu0313.lanes.compose.motionTarget
import io.github.seu0313.lanes.compose.rememberMotionTimeline

/** Plays the shared Arrival timeline on Compose layouts with the same controls as the View demo. */
class ComposeArrivalActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val document = assets.open("arrival.lanes.json").bufferedReader().use { MotionDocument.load(it) }
        setContent {
            MaterialTheme(colorScheme = darkColorScheme(primary = Color(0xFFD7BEFF))) {
                ArrivalScreen(document, onShowViews = ::finish)
            }
        }
    }
}

@Composable
private fun ArrivalScreen(document: MotionDocument, onShowViews: () -> Unit) {
    val timeline = rememberMotionTimeline(document)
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
            ArrivalCard(Modifier.motionTarget("card", timeline))
            Spacer(Modifier.height(30.dp))
            Badge(Modifier.motionTarget("badge", timeline))
            Spacer(Modifier.height(15.dp))
            Text(
                stringResource(R.string.arrival_title),
                Modifier.fillMaxWidth().motionTarget("title", timeline),
                color = Color(0xFFF9F5FF),
                fontSize = 30.sp,
                fontWeight = FontWeight.Medium,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(9.dp))
            Text(
                stringResource(R.string.arrival_detail),
                Modifier.fillMaxWidth().motionTarget("detail", timeline),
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
private fun ReplayButton(timeline: ComposeMotionTimeline) {
    // Reading the playhead here keeps per-frame recomposition inside this button.
    val finished = !timeline.isPlaying && timeline.currentTime == timeline.duration
    Button(
        onClick = { timeline.replay() },
        modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp).motionTarget("action", timeline),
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

private fun ComposeMotionTimeline.replay() {
    pause()
    seek(0.0)
    forward.play()
}

@Composable
private fun PlaybackPanel(timeline: ComposeMotionTimeline) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Color(0xFF211733))
            .border(1.dp, Color(0xFF4B3B64), RoundedCornerShape(16.dp))
            .padding(start = 8.dp, top = 6.dp, end = 8.dp, bottom = 10.dp),
    ) {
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
private fun PlaybackButton(text: Int, modifier: Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    TextButton(onClick = onClick, modifier = modifier.heightIn(min = 48.dp), enabled = enabled) {
        Text(stringResource(text), fontSize = 11.sp, maxLines = 1)
    }
}

@Composable
private fun ArrivalCard(modifier: Modifier) {
    val shape = RoundedCornerShape(22.dp)
    // motionTarget comes first so the transform also applies to the clip, fill, and border.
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
