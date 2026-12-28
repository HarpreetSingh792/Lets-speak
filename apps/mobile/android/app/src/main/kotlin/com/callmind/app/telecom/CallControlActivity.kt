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
import android.widget.ImageView
import android.widget.Toast
import android.widget.LinearLayout
import android.widget.TextView
import com.callmind.app.MainActivity

class CallControlActivity : Activity() {
    private var number = ""
    private var contactName = ""
    private var state = -1
    private var incomingActionPending = false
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
        contactName = intent.getStringExtra("contactName").orEmpty()
        state = intent.getIntExtra("state", -1)
        incomingActionPending = state == android.telecom.Call.STATE_DISCONNECTING
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    private fun glassBackground(): GradientDrawable = GradientDrawable().apply {
        setColor(Color.rgb(24, 36, 32))
        cornerRadius = dp(28).toFloat()
        setStroke(dp(1), Color.argb(90, 66, 211, 146))
    }

    private fun button(
        label: String,
        action: () -> Unit,
        primary: Boolean = false,
        enabled: Boolean = true
    ): Button = Button(this).apply {
        text = label
        isAllCaps = false
        textSize = 14f
        isEnabled = enabled
        setTextColor(
            if (!enabled) Color.rgb(130, 145, 138)
            else if (primary) Color.rgb(5, 24, 15) else Color.WHITE
        )
        background = GradientDrawable().apply {
            setColor(
                if (!enabled) Color.rgb(35, 43, 40)
                else if (primary) green else Color.rgb(35, 50, 45)
            )
            cornerRadius = dp(18).toFloat()
            if (enabled && !primary) setStroke(dp(1), Color.argb(90, 66, 211, 146))
        }
        isSoundEffectsEnabled = false
        setOnClickListener { if (enabled) action() }
    }

    private fun render() {
        if (state == android.telecom.Call.STATE_RINGING ||
            state == android.telecom.Call.STATE_DISCONNECTING
        ) {
            renderIncomingCall()
            return
        }
        renderActiveCall()
    }

    private fun renderIncomingCall() {
        window.statusBarColor = Color.BLACK
        window.navigationBarColor = Color.BLACK
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        )

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(28), dp(42), dp(28), dp(34))
            setBackgroundColor(Color.BLACK)
        }
        val brand = TextView(this).apply {
            text = "CALLMIND"
            textSize = 13f
            letterSpacing = 0.28f
            setTextColor(green)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }
        root.addView(brand, LinearLayout.LayoutParams(-1, dp(30)))
        root.addView(android.view.View(this), LinearLayout.LayoutParams(1, 0, 1f))

        val avatar = TextView(this).apply {
            val identity = contactName.ifBlank { number }
            text = identity.firstOrNull()?.uppercaseChar()?.toString() ?: "?"
            textSize = 42f
            setTextColor(Color.rgb(145, 238, 194))
            typeface = Typeface.DEFAULT
            gravity = Gravity.CENTER
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.rgb(21, 83, 58), Color.rgb(10, 42, 31))
            ).apply {
                shape = GradientDrawable.OVAL
                setStroke(dp(1), Color.argb(150, 66, 211, 146))
            }
        }
        root.addView(avatar, LinearLayout.LayoutParams(dp(116), dp(116)))

        val incomingLabel = TextView(this).apply {
            text = if (incomingActionPending) "DECLINING CALL" else "INCOMING CALL"
            textSize = 12f
            letterSpacing = 0.18f
            setTextColor(green)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, dp(34), 0, dp(12))
        }
        root.addView(incomingLabel, LinearLayout.LayoutParams(-1, -2))

        val title = TextView(this).apply {
            text = contactName.ifBlank { if (number.isBlank()) "Unknown caller" else number }
            textSize = 31f
            setTextColor(Color.WHITE)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            gravity = Gravity.CENTER
            maxLines = 2
            setPadding(0, 0, 0, dp(9))
        }
        root.addView(title, LinearLayout.LayoutParams(-1, -2))

        val numberLabel = TextView(this).apply {
            text = if (contactName.isNotBlank()) number else "SIM call"
            textSize = 16f
            setTextColor(Color.rgb(164, 170, 167))
            gravity = Gravity.CENTER
        }
        root.addView(numberLabel, LinearLayout.LayoutParams(-1, -2))
        root.addView(android.view.View(this), LinearLayout.LayoutParams(1, 0, 1f))

        val actions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        actions.addView(
            incomingAction("Decline", true, Color.rgb(225, 65, 72), !incomingActionPending) {
                val accepted = MainActivity.service?.rejectCurrentCall() == true
                if (accepted) {
                    incomingActionPending = true
                    renderIncomingCall()
                } else {
                    Toast.makeText(this, "Call is no longer ringing. Refreshing call state.", Toast.LENGTH_SHORT).show()
                }
            },
            LinearLayout.LayoutParams(0, -2, 1f)
        )
        actions.addView(
            incomingAction("Answer", false, Color.rgb(18, 167, 101), !incomingActionPending) {
                val accepted = MainActivity.service?.answerCurrentCall() == true
                if (accepted) {
                    incomingActionPending = true
                    renderIncomingCall()
                } else {
                    Toast.makeText(this, "Call is no longer ringing.", Toast.LENGTH_SHORT).show()
                }
            },
            LinearLayout.LayoutParams(0, -2, 1f)
        )
        root.addView(actions, LinearLayout.LayoutParams(-1, -2))
        setContentView(root)
    }

    private fun incomingAction(
        label: String,
        decline: Boolean,
        color: Int,
        enabled: Boolean,
        action: () -> Unit
    ): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER
        isClickable = enabled
        isFocusable = enabled
        alpha = if (enabled) 1f else 0.55f
        setOnClickListener { if (enabled) action() }

        val icon = ImageView(this@CallControlActivity).apply {
            setImageResource(android.R.drawable.sym_action_call)
            setColorFilter(Color.WHITE)
            rotation = if (decline) 135f else 0f
            scaleType = ImageView.ScaleType.CENTER_INSIDE
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(color)
            }
            setPadding(dp(22), dp(22), dp(22), dp(22))
            contentDescription = label
        }
        addView(icon, LinearLayout.LayoutParams(dp(74), dp(74)))
        val caption = TextView(this@CallControlActivity).apply {
            text = label
            textSize = 14f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, dp(12), 0, 0)
        }
        addView(caption, LinearLayout.LayoutParams(-1, -2))
    }

    private fun renderActiveCall() {
        val service = MainActivity.service
        val isHeld = state == android.telecom.Call.STATE_HOLDING
        val isMuted = service?.isMutedNow == true
        val isSpeaker = service?.isSpeakerEnabledNow == true
        val speakerSupported = service?.isSpeakerRouteSupportedNow == true
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(22), dp(28), dp(22), dp(28))
            setBackgroundColor(screenBackgroundColor)
        }
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(22), dp(28), dp(22), dp(24))
            background = glassBackground()
        }
        val brand = TextView(this).apply {
            text = "CALLMIND"
            textSize = 12f
            letterSpacing = 0.2f
            setTextColor(green)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }
        val avatar = TextView(this).apply {
            text = if (number.isBlank()) "?" else number.takeLast(2)
            textSize = 27f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.rgb(39, 75, 59))
                setStroke(dp(1), Color.argb(120, 66, 211, 146))
            }
        }
        val avatarHolder = LinearLayout(this).apply {
            gravity = Gravity.CENTER
            setPadding(0, dp(22), 0, dp(12))
            addView(avatar, LinearLayout.LayoutParams(dp(86), dp(86)))
        }
        val title = TextView(this).apply {
            text = contactName.ifBlank { if (number.isBlank()) "Unknown caller" else number }
            textSize = 25f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, dp(8), 0, dp(8))
        }
        val numberLabel = TextView(this).apply {
            text = number
            textSize = 15f
            setTextColor(Color.LTGRAY)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dp(6))
            visibility = if (contactName.isBlank() || number.isBlank()) android.view.View.GONE else android.view.View.VISIBLE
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
            setTextColor(if (isHeld) green else Color.LTGRAY)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dp(24))
        }
        card.addView(brand)
        card.addView(avatarHolder)
        card.addView(title)
        card.addView(numberLabel)
        card.addView(status)

        if (state == android.telecom.Call.STATE_RINGING) {
            card.addView(button("Answer", { MainActivity.service?.answerCurrentCall(); finish() }, true), params())
            card.addView(button("Decline", { MainActivity.service?.rejectCurrentCall(); finish() }), params())
        } else {
            val firstRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
            }
            firstRow.addView(button(if (isMuted) "Unmute" else "Mute", {
                MainActivity.service?.toggleMute()
            }, primary = isMuted), weightedParams())
            firstRow.addView(button("Keypad", { showDtmfPad() }), weightedParams())
            firstRow.addView(button(if (isSpeaker) "Speaker on" else "Speaker", {
                MainActivity.service?.toggleSpeaker()
            }, primary = isSpeaker, enabled = speakerSupported), weightedParams())
            card.addView(firstRow)

            val secondRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
            }
            secondRow.addView(button(if (isHeld) "Resume" else "Hold", {
                MainActivity.service?.toggleHold()
            }, primary = isHeld), weightedParams())
            secondRow.addView(button("Record", {}, enabled = false), weightedParams())
            secondRow.addView(button("Noise reduction", {}, enabled = false), weightedParams())
            card.addView(secondRow)
            card.addView(button("End call", { MainActivity.service?.endCurrentCall(); finish() }, primary = true), params())
        }

        val capabilityNote = TextView(this).apply {
            text = "Recording and call noise reduction are unavailable for this SIM call on this Android build. Speaker routing is disabled if Android does not report a supported speaker route. Android does not expose a supported two-way call-audio capture or third-party uplink noise-control API here."
            textSize = 11f
            setTextColor(Color.LTGRAY)
            gravity = Gravity.CENTER
            setPadding(dp(10), dp(18), dp(10), 0)
        }
        card.addView(capabilityNote)
        root.addView(card, LinearLayout.LayoutParams(-1, -2))
        setContentView(root)
    }

    private fun params(): LinearLayout.LayoutParams = LinearLayout.LayoutParams(-1, dp(52)).apply {
        topMargin = dp(10)
    }

    private fun weightedParams(): LinearLayout.LayoutParams = LinearLayout.LayoutParams(0, dp(54), 1f).apply {
        setMargins(dp(3), dp(7), dp(3), dp(7))
    }

    private fun showDtmfPad() {
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), dp(12), dp(12), dp(12))
        }
        val entered = StringBuilder()
        val display = TextView(this).apply {
            text = ""
            textSize = 22f
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            setPadding(0, dp(4), 0, dp(14))
        }
        panel.addView(display, LinearLayout.LayoutParams(-1, dp(44)))
        val digits = listOf("1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#")
        for (row in 0 until 4) {
            val line = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            for (column in 0 until 3) {
                val digit = digits[row * 3 + column]
                val key = button(digit, {
                    entered.append(digit)
                    display.text = entered.toString()
                    MainActivity.service?.playDtmf(digit.first())
                    Handler(Looper.getMainLooper()).postDelayed({ MainActivity.service?.stopDtmf() }, 180)
                })
                line.addView(key, weightedParams())
            }
            panel.addView(line)
        }
        panel.addView(button("Delete", {
            if (entered.isNotEmpty()) {
                entered.deleteCharAt(entered.length - 1)
                display.text = entered.toString()
            }
        }), params())
        AlertDialog.Builder(this)
            .setTitle("Keypad")
            .setView(panel)
            .setPositiveButton("Done", null)
            .show()
    }
}
