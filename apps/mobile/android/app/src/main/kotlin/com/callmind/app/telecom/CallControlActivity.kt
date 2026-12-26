package com.callmind.app.telecom

import android.app.Activity
import android.app.AlertDialog
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import com.callmind.app.MainActivity

class CallControlActivity : Activity() {
    private var number = ""
    private var state = -1
    private val green = Color.rgb(66, 211, 146)
    private val screenBackgroundColor = Color.rgb(10, 17, 16)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        readIntent(intent)
        if (state == android.telecom.Call.STATE_DISCONNECTED) { finish(); return }
        render()
    }

    override fun onNewIntent(intent: android.content.Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            setIntent(intent)
            readIntent(intent)
            if (state == android.telecom.Call.STATE_DISCONNECTED) { finish(); return }
            render()
        }
    }

    private fun readIntent(intent: android.content.Intent) {
        number = intent.getStringExtra("number").orEmpty()
        state = intent.getIntExtra("state", -1)
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    private fun glassBackground(): GradientDrawable = GradientDrawable().apply {
        setColor(Color.rgb(24, 36, 32))
        cornerRadius = dp(24).toFloat()
        setStroke(dp(1), Color.argb(90, 66, 211, 146))
    }

    private fun button(label: String, action: () -> Unit, primary: Boolean = false): Button {
        return Button(this).apply {
            text = label
            isAllCaps = false
            textSize = 15f
            setTextColor(if (primary) Color.rgb(5, 24, 15) else Color.WHITE)
            background = GradientDrawable().apply {
                setColor(if (primary) green else Color.rgb(35, 50, 45))
                cornerRadius = dp(18).toFloat()
                if (!primary) setStroke(dp(1), Color.argb(90, 66, 211, 146))
            }
            setOnClickListener { action() }
        }
    }

    private fun render() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(24), dp(36), dp(24), dp(36))
            setBackgroundColor(screenBackgroundColor)
        }
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(24), dp(32), dp(24), dp(28))
            background = glassBackground()
        }
        val brand = TextView(this).apply {
            text = "CALLMIND"
            textSize = 12f
            letterSpacing = 0.18f
            setTextColor(green)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }
        val title = TextView(this).apply {
            text = if (number.isBlank()) "Unknown caller" else number
            textSize = 27f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, dp(24), 0, dp(8))
        }
        val status = TextView(this).apply {
            text = when (state) {
                android.telecom.Call.STATE_RINGING -> "Incoming call"
                android.telecom.Call.STATE_DIALING -> "Calling…"
                android.telecom.Call.STATE_CONNECTING -> "Connecting…"
                android.telecom.Call.STATE_ACTIVE -> "Connected"
                android.telecom.Call.STATE_HOLDING -> "On hold"
                else -> "Call"
            }
            textSize = 15f
            setTextColor(Color.LTGRAY)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dp(28))
        }
        card.addView(brand)
        card.addView(title)
        card.addView(status)

        if (state == android.telecom.Call.STATE_RINGING) {
            card.addView(button("Answer", { MainActivity.service?.answerCurrentCall(); finish() }, true), params())
            card.addView(button("Decline", { MainActivity.service?.rejectCurrentCall(); finish() }), params())
        } else {
            val firstRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
            firstRow.addView(button("Mute", { MainActivity.service?.toggleMute() }, true), weightedParams())
            firstRow.addView(button("Speaker", { MainActivity.service?.toggleSpeaker() }), weightedParams())
            card.addView(firstRow)
            val secondRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
            secondRow.addView(button("Hold", { MainActivity.service?.toggleHold() }), weightedParams())
            secondRow.addView(button("Keypad", { showDtmfPad() }), weightedParams())
            card.addView(secondRow)
            card.addView(button("End call", { MainActivity.service?.endCurrentCall(); finish() }), params())
        }

        val recordingNotice = TextView(this).apply {
            text = "Call recording unavailable for this SIM call on this Android build. CallMind will not create an incomplete recording."
            textSize = 12f
            setTextColor(Color.LTGRAY)
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(18), dp(12), 0)
        }
        card.addView(recordingNotice)
        root.addView(card, LinearLayout.LayoutParams(-1, -2))
        setContentView(root)
    }

    private fun params(): LinearLayout.LayoutParams = LinearLayout.LayoutParams(-1, dp(52)).apply {
        topMargin = dp(10)
    }

    private fun weightedParams(): LinearLayout.LayoutParams = LinearLayout.LayoutParams(0, dp(52), 1f).apply {
        setMargins(dp(4), dp(8), dp(4), dp(8))
    }

    private fun showDtmfPad() {
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), dp(12), dp(12), dp(12))
        }
        val digits = listOf("1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#")
        for (row in 0 until 4) {
            val line = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            for (column in 0 until 3) {
                val digit = digits[row * 3 + column]
                line.addView(button(digit, {
                    MainActivity.service?.playDtmf(digit.first())
                    Handler(Looper.getMainLooper()).postDelayed({ MainActivity.service?.stopDtmf() }, 180)
                }), weightedParams())
            }
            panel.addView(line)
        }
        AlertDialog.Builder(this)
            .setTitle("Keypad")
            .setView(panel)
            .setPositiveButton("Done", null)
            .show()
    }
}
