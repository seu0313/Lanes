package motion.demo

import android.app.Activity
import android.content.res.ColorStateList
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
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
import android.widget.TextView
import kotlin.math.roundToInt
import motion.MotionDocument
import motion.android.ViewMotionPlayer

class ArrivalActivity : Activity() {
    private lateinit var player: ViewMotionPlayer
    private lateinit var document: MotionDocument
    private lateinit var action: Button

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        document = assets.open("arrival.motion.json").bufferedReader().use { MotionDocument.load(it) }
        player = ViewMotionPlayer()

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

        val card = arrivalCard()
        val badge = badge()
        val title = label(R.string.arrival_title, 30f, "#F9F5FF", medium = true)
        val detail = label(R.string.arrival_detail, 16f, "#C7BCDE")
        action = replayButton()
        column.addView(card, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        column.addView(badge, LinearLayout.LayoutParams(52.dp, 52.dp).apply { topMargin = 30.dp })
        column.addView(title, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 15.dp })
        column.addView(detail, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 9.dp })
        column.addView(action, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 30.dp })
        player.bind("card", card)
        player.bind("badge", badge)
        player.bind("title", title)
        player.bind("detail", detail)
        player.bind("action", action)

        setContentView(viewport)
        if (savedInstanceState == null) {
            viewport.viewTreeObserver.addOnPreDrawListener(object : ViewTreeObserver.OnPreDrawListener {
                override fun onPreDraw(): Boolean {
                    viewport.viewTreeObserver.removeOnPreDrawListener(this)
                    replay()
                    return true
                }
            })
        }
    }

    override fun onDestroy() {
        player.cancel()
        super.onDestroy()
    }

    private fun replay() {
        action.isEnabled = false
        player.play(document) { action.isEnabled = true }
    }

    private fun arrivalCard(): View = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = rounded("#2B2144", 22, "#4A386A")
        clipToOutline = true

        val ribbon = View(context).apply {
            background = GradientDrawable(
                GradientDrawable.Orientation.LEFT_RIGHT,
                intArrayOf(Color.parseColor("#7250CF"), Color.parseColor("#D3B9FF")),
            )
        }
        addView(ribbon, LinearLayout.LayoutParams(MATCH_PARENT, 7.dp))

        val body = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(23.dp, 19.dp, 23.dp, 18.dp)
        }
        val eyebrow = label(R.string.card_label, 12f, "#D4B7FF", medium = true).apply {
            gravity = Gravity.START
            letterSpacing = 0.23f
        }
        val destination = label(R.string.destination, 46f, "#FAF6FF", medium = true).apply {
            gravity = Gravity.START
        }
        body.addView(eyebrow)
        body.addView(destination, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = 6.dp })
        addView(body)

        val perforation = object : View(context) {
            private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#6C548A") }

            override fun onDraw(canvas: Canvas) {
                var x = 23.dp.toFloat()
                while (x < width - 23.dp) {
                    canvas.drawRoundRect(x, 0f, x + 4.dp, 2.dp.toFloat(), 1.dp.toFloat(), 1.dp.toFloat(), paint)
                    x += 9.dp
                }
            }
        }
        addView(perforation, LinearLayout.LayoutParams(MATCH_PARENT, 2.dp).apply { bottomMargin = 22.dp })
    }

    private fun badge(): View = object : View(this) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#EDDDFF")
            strokeWidth = 2.dp.toFloat()
            strokeCap = Paint.Cap.ROUND
        }

        init {
            background = rounded("#452877", 26, "#8B60D5")
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        }

        override fun onDraw(canvas: Canvas) {
            val cx = width / 2f
            val cy = height / 2f
            canvas.drawLine(cx - 7.dp, cy, cx - 2.dp, cy + 5.dp, paint)
            canvas.drawLine(cx - 2.dp, cy + 5.dp, cx + 8.dp, cy - 5.dp, paint)
        }
    }

    private fun replayButton(): Button = Button(this).apply {
        setText(R.string.replay)
        isAllCaps = false
        textSize = 16f
        setTextColor(Color.parseColor("#21133A"))
        typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        minHeight = 50.dp
        setPadding(24.dp, 12.dp, 24.dp, 12.dp)
        stateListAnimator = null
        background = RippleDrawable(
            ColorStateList.valueOf(Color.parseColor("#3321133A")),
            rounded("#D7BEFF", 14),
            null,
        )
        setOnClickListener { replay() }
    }

    private fun label(text: Int, size: Float, color: String, medium: Boolean = false) = TextView(this).apply {
        setText(text)
        textSize = size
        setTextColor(Color.parseColor(color))
        gravity = Gravity.CENTER
        typeface = Typeface.create(if (medium) "sans-serif-medium" else "sans-serif", Typeface.NORMAL)
        includeFontPadding = false
    }

    private fun rounded(fill: String, radius: Int, stroke: String? = null) = GradientDrawable().apply {
        cornerRadius = radius.dp.toFloat()
        setColor(Color.parseColor(fill))
        if (stroke != null) setStroke(1.dp, Color.parseColor(stroke))
    }

    private val Int.dp: Int get() = (this * resources.displayMetrics.density).roundToInt()
}
