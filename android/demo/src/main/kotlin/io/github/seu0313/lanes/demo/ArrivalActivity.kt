package io.github.seu0313.lanes.demo

import android.app.Activity
import android.content.Intent
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.RectF
import android.graphics.Path
import android.graphics.LinearGradient
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.ViewTreeObserver
import android.view.WindowInsets
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView
import kotlin.math.roundToInt
import io.github.seu0313.lanes.LanesDocument
import io.github.seu0313.lanes.view.ViewTimeline
import io.github.seu0313.lanes.view.timeline

class ArrivalActivity : Activity() {
    private lateinit var timeline: ViewTimeline
    private lateinit var action: View
    private lateinit var seekBar: SeekBar
    private lateinit var timeLabel: TextView
    private lateinit var pause: Button
    private lateinit var laneChart: LaneChartView
    private lateinit var captionView: TextView
    private val refreshPlayback = Runnable { updatePlaybackControls() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        timeline = assets.open("arrival.lanes.json").bufferedReader().use { LanesDocument.load(it) }.timeline()

        val viewport = ScrollView(this).apply {
            isFillViewport = true
            isVerticalScrollBarEnabled = false
            setBackgroundColor(Color.parseColor("#151126"))
        }
        if (Build.VERSION.SDK_INT >= 35) {
            viewport.setOnApplyWindowInsetsListener { view, insets ->
                val safe = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                view.setPadding(safe.left, safe.top, safe.right, safe.bottom)
                insets
            }
        }

        val stage = FrameLayout(this).apply {
            clipChildren = false
            clipToPadding = false
            setPadding(24.dp, 32.dp, 24.dp, 32.dp)
        }
        viewport.addView(stage, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            clipChildren = false
            clipToPadding = false
        }
        stage.addView(column, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.CENTER))
        stage.addOnLayoutChangeListener { view, _, _, _, _, _, _, _, _ ->
            val width = (view.width - view.paddingLeft - view.paddingRight).coerceIn(0, 380.dp)
            if (width > 0 && column.layoutParams.width != width) {
                column.layoutParams = column.layoutParams.apply { this.width = width }
            }
        }

        // The scene matches the iOS and web Arrival demos: same colors, sizes, and spacing in dp.
        val card = ArrivalCardView(this)
        val badge = badge()
        val title = label(R.string.arrival_title, 34f, Color.WHITE, bold = true)
        val detail = label(R.string.arrival_detail, 17f, ArrivalColors.Detail)
        action = ReplayButtonView(this).apply { setOnClickListener { replay() } }
        column.addView(composeVersionLink(), LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT))
        column.addView(playbackPanel(), LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
            bottomMargin = 24.dp
        })
        column.addView(card, LinearLayout.LayoutParams(MATCH_PARENT, 158.dp))
        column.addView(badge, LinearLayout.LayoutParams(52.dp, 52.dp).apply { topMargin = 23.dp })
        column.addView(title, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 14.dp })
        column.addView(detail, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 14.dp })
        column.addView(action, LinearLayout.LayoutParams(MATCH_PARENT, 50.dp).apply { topMargin = 24.dp })
        timeline.bind("card", card)
        timeline.bind("badge", badge)
        timeline.bind("title", title)
        timeline.bind("detail", detail)
        timeline.bind("action", action)

        setContentView(viewport)
        viewport.viewTreeObserver.addOnPreDrawListener(object : ViewTreeObserver.OnPreDrawListener {
            override fun onPreDraw(): Boolean {
                viewport.viewTreeObserver.removeOnPreDrawListener(this)
                if (savedInstanceState == null) {
                    replay()
                } else {
                    timeline.seek(savedInstanceState.getDouble("playbackTime", timeline.duration))
                    updatePlaybackControls()
                }
                return true
            }
        })
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putDouble("playbackTime", timeline.currentTime)
        super.onSaveInstanceState(outState)
    }

    override fun onStop() {
        timeline.pause()
        updatePlaybackControls()
        super.onStop()
    }

    override fun onDestroy() {
        seekBar.removeCallbacks(refreshPlayback)
        timeline.cancel()
        super.onDestroy()
    }

    private fun replay() {
        timeline.pause()
        timeline.seek(0.0)
        play(timeline.forward)
    }

    private fun play(direction: ViewTimeline) {
        direction.play { updatePlaybackControls() }
        updatePlaybackControls()
    }

    private fun updatePlaybackControls() {
        seekBar.removeCallbacks(refreshPlayback)
        val duration = timeline.duration
        val position = timeline.currentTime
        if (duration > 0.0) seekBar.progress = (position / duration * seekBar.max).roundToInt()
        timeLabel.text = getString(R.string.playback_time, position, duration)
        laneChart.time = position
        captionView.text = laneCaption(this, timeline.intervals, duration, position)
        pause.isEnabled = timeline.isPlaying
        action.isEnabled = !timeline.isPlaying && position == duration
        if (timeline.isPlaying) seekBar.postOnAnimation(refreshPlayback)
    }

    private fun playbackPanel(): View = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = rounded("#211733", 16, "#4B3B64")
        setPadding(14.dp, 14.dp, 14.dp, 10.dp)

        addView(label(R.string.lanes_title, 16f, Color.parseColor("#F9F5FF"), medium = true).apply { gravity = Gravity.START })
        addView(label(R.string.lanes_explanation, 12.5f, Color.parseColor("#B9A9CF")).apply {
            gravity = Gravity.START
            setLineSpacing(0f, 1.25f)
        }, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 5.dp })
        laneChart = LaneChartView(context).apply { show(timeline.intervals, timeline.duration) }
        addView(laneChart, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 14.dp })
        captionView = TextView(context).apply {
            textSize = 12f
            typeface = Typeface.MONOSPACE
            setTextColor(Color.parseColor("#E8DCFF"))
            // Reserve the longest caption so the scene below does not shift during playback.
            minLines = 4
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        addView(captionView, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 10.dp })

        val buttons = LinearLayout(context)
        buttons.addView(playbackButton(R.string.replay, ::replay), controlWidth())
        buttons.addView(playbackButton(R.string.play_backward) { play(timeline.backward) }, controlWidth())
        pause = playbackButton(R.string.pause_playback) {
            timeline.pause()
            updatePlaybackControls()
        }
        buttons.addView(pause, controlWidth())
        buttons.addView(playbackButton(R.string.play_forward) { play(timeline.forward) }, controlWidth())
        addView(buttons, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))

        seekBar = SeekBar(context).apply {
            max = 1000
            contentDescription = getString(R.string.playback_position)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(view: SeekBar, progress: Int, fromUser: Boolean) {
                    if (fromUser) {
                        timeline.seek(timeline.duration * (progress.toDouble() / view.max))
                        updatePlaybackControls()
                    }
                }
                override fun onStartTrackingTouch(view: SeekBar) = Unit
                override fun onStopTrackingTouch(view: SeekBar) = Unit
            })
        }
        addView(seekBar, LinearLayout.LayoutParams(MATCH_PARENT, 48.dp))
        timeLabel = TextView(context).apply {
            textSize = 12f
            setTextColor(Color.parseColor("#D5C5ED"))
            gravity = Gravity.END
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            setPadding(8.dp, 0, 8.dp, 0)
        }
        addView(timeLabel, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
    }

    private fun composeVersionLink() = Button(this, null, android.R.attr.borderlessButtonStyle).apply {
        setText(R.string.show_compose)
        isAllCaps = false
        setTextColor(Color.parseColor("#D4B7FF"))
        setOnClickListener { startActivity(Intent(context, ComposeArrivalActivity::class.java)) }
    }

    private fun controlWidth() = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)

    private fun playbackButton(text: Int, click: () -> Unit) = Button(this).apply {
        setText(text)
        isAllCaps = false
        textSize = 11f
        minHeight = 48.dp
        minWidth = 0
        setPadding(2.dp, 0, 2.dp, 0)
        setOnClickListener { click() }
    }

    private fun badge(): View = object : View(this) {
        private val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ArrivalColors.Accent }

        init {
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        }

        override fun onDraw(canvas: Canvas) {
            canvas.drawCircle(width / 2f, height / 2f, width / 2f, fill)
            val size = 28.dp.toFloat()
            Glyph.Check.draw(canvas, (width - size) / 2, (height - size) / 2, size, ArrivalColors.Ink)
        }
    }

    private fun label(text: Int, size: Float, color: Int, bold: Boolean = false, medium: Boolean = false) = TextView(this).apply {
        setText(text)
        textSize = size
        setTextColor(color)
        gravity = Gravity.CENTER
        typeface = Typeface.create(if (medium) "sans-serif-medium" else "sans-serif", if (bold) Typeface.BOLD else Typeface.NORMAL)
        includeFontPadding = false
    }

    private fun rounded(fill: String, radius: Int, stroke: String? = null) = GradientDrawable().apply {
        cornerRadius = radius.dp.toFloat()
        setColor(Color.parseColor(fill))
        if (stroke != null) setStroke(1.dp, Color.parseColor(stroke))
    }

    private val Int.dp: Int get() = (this * resources.displayMetrics.density).roundToInt()
}

/** The Arrival ticket: a gradient card with an accent bar along the top, the destination, and an arrival icon. */
private class ArrivalCardView(context: Context) : LinearLayout(context) {
    private val density = resources.displayMetrics.density
    private val radius = 24 * density
    private val bounds = RectF()
    private val clip = Path()
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val bar = Paint(Paint.ANTI_ALIAS_FLAG)
    private val border = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = density
        color = ArrivalColors.CardBorder
    }

    init {
        orientation = HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        setWillNotDraw(false)
        setPadding((24 * density).toInt(), 0, (24 * density).toInt(), 0)
        contentDescription = context.getString(R.string.card_description)

        val text = LinearLayout(context).apply { orientation = VERTICAL }
        text.addView(TextView(context).apply {
            setText(R.string.card_label)
            textSize = 12f
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
            letterSpacing = 0.25f
            setTextColor(ArrivalColors.Accent)
            includeFontPadding = false
        })
        text.addView(TextView(context).apply {
            setText(R.string.destination)
            textSize = 39f
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            setTextColor(Color.WHITE)
            includeFontPadding = false
            maxLines = 1
        }, LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { topMargin = (7 * density).toInt() })
        addView(text, LayoutParams(0, WRAP_CONTENT, 1f))

        val icon = object : View(context) {
            private val tile = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ArrivalColors.IconFill }

            override fun onDraw(canvas: Canvas) {
                canvas.drawRoundRect(0f, 0f, width.toFloat(), height.toFloat(), 15 * density, 15 * density, tile)
                val size = 30 * density
                Glyph.Airplane.draw(canvas, (width - size) / 2, (height - size) / 2, size, ArrivalColors.Accent)
            }
        }
        addView(icon, LayoutParams((54 * density).toInt(), (54 * density).toInt()).apply { marginStart = (8 * density).toInt() })
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        bounds.set(0f, 0f, w.toFloat(), h.toFloat())
        clip.reset()
        clip.addRoundRect(bounds, radius, radius, Path.Direction.CW)
        fill.shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), ArrivalColors.CardTop, ArrivalColors.CardBottom, Shader.TileMode.CLAMP)
        bar.shader = LinearGradient(0f, 0f, w.toFloat(), 0f, ArrivalColors.BarStart, ArrivalColors.Accent, Shader.TileMode.CLAMP)
    }

    override fun onDraw(canvas: Canvas) {
        canvas.save()
        canvas.clipPath(clip)
        canvas.drawRect(bounds, fill)
        canvas.drawRect(0f, 0f, bounds.right, 6 * density, bar)
        canvas.restore()
    }

    override fun dispatchDraw(canvas: Canvas) {
        super.dispatchDraw(canvas)
        val inset = border.strokeWidth / 2
        canvas.drawRoundRect(inset, inset, bounds.right - inset, bounds.bottom - inset, radius - inset, radius - inset, border)
    }
}

/** A capsule Replay button with an icon. It dims its face when disabled because the lane animates the view's alpha. */
private class ReplayButtonView(context: Context) : View(context) {
    private val density = resources.displayMetrics.density
    private val label = context.getString(R.string.replay)
    private val face = Paint(Paint.ANTI_ALIAS_FLAG)
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = 17 * resources.displayMetrics.scaledDensity
        typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
        color = ArrivalColors.Ink
    }

    init {
        isClickable = true
        isFocusable = true
        contentDescription = label
    }

    override fun getAccessibilityClassName(): CharSequence = Button::class.java.name

    override fun setEnabled(enabled: Boolean) {
        super.setEnabled(enabled)
        invalidate()
    }

    override fun drawableStateChanged() {
        super.drawableStateChanged()
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        val alpha = if (isEnabled) 255 else 128
        face.color = if (isPressed) 0xFFC8B6FF.toInt() else ArrivalColors.Accent
        face.alpha = alpha
        canvas.drawRoundRect(0f, 0f, width.toFloat(), height.toFloat(), height / 2f, height / 2f, face)

        val icon = 22 * density
        val gap = 6 * density
        val textWidth = text.measureText(label)
        val left = (width - icon - gap - textWidth) / 2
        val ink = (alpha shl 24) or (ArrivalColors.Ink and 0xFFFFFF)
        Glyph.Replay.draw(canvas, left, (height - icon) / 2, icon, ink)
        text.color = ink
        canvas.drawText(label, left + icon + gap, height / 2f - (text.descent() + text.ascent()) / 2, text)
    }
}
