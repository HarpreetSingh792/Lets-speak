package com.callmind.app.telecom

import android.app.Activity
import android.app.AlertDialog
import android.app.Dialog
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.text.SpannableString
import android.text.Spanned
import android.text.style.RelativeSizeSpan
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
    private var compactIncomingLayout = false
    private val green = Color.rgb(66, 211, 146)
    private val screenBackgroundColor = Color.rgb(10, 17, 16)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        actionBar?.hide()
        window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        readIntent(intent)
        if (state == android.telecom.Call.STATE_DISCONNECTED || state == android.telecom.Call.STATE_DISCONNECTING) { finish(); return }
        render()
    }

    private val callEndedReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) { finish() }
    }

    override fun onStart() {
        super.onStart()
        val filter = IntentFilter(CallMindInCallService.ACTION_CALL_ENDED)
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            registerReceiver(callEndedReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(callEndedReceiver, filter)
        }
    }

    override fun onStop() {
        try { unregisterReceiver(callEndedReceiver) } catch (_: IllegalArgumentException) { }
        super.onStop()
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
        setOnClickListener {
            if (enabled) {
                animate().cancel()
                scaleX = 0.96f
                scaleY = 0.96f
                animate().scaleX(1f).scaleY(1f).setDuration(150).start()
                action()
            }
        }
    }

    private fun render() {
        if (state == android.telecom.Call.STATE_DISCONNECTED ||
            state == android.telecom.Call.STATE_DISCONNECTING
        ) {
            finish()
            return
        }
        if (state == android.telecom.Call.STATE_RINGING) {
            renderIncomingCall()
            return
        }
        renderActiveCall()
    }

    private fun renderIncomingCall() {
        window.statusBarColor = Color.rgb(20, 15, 21)
        window.navigationBarColor = Color.rgb(20, 15, 21)
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        )

        val screenHeightDp = (resources.displayMetrics.heightPixels / resources.displayMetrics.density).toInt()
        compactIncomingLayout = resources.configuration.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE || screenHeightDp < 700

        // Use weighted native layouts so the caller block stays at the top
        // and the answer/decline controls remain 35dp above the bottom on
        // short, tall, and landscape-sized windows.
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(
                dp(28),
                dp(if (compactIncomingLayout) 30 else 48),
                dp(28),
                dp(if (compactIncomingLayout) 52 else 76),
            )
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.rgb(30, 18, 29), Color.rgb(13, 20, 19), Color.rgb(26, 24, 31))
            )
        }

        val callerSection = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
        }
        val topLabel = TextView(this).apply {
            text = if (incomingActionPending) "Please wait…" else "Incoming call"
            textSize = 17f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        }
        callerSection.addView(topLabel, LinearLayout.LayoutParams(-1, dp(if (compactIncomingLayout) 38 else 42)))

        callerSection.addView(android.view.View(this), LinearLayout.LayoutParams(1, dp(if (compactIncomingLayout) 16 else 32)))

        val identity = contactName.ifBlank { number }.ifBlank { "Unknown caller" }
        val avatar = TextView(this).apply {
            text = identity.firstOrNull()?.uppercaseChar()?.toString() ?: "?"
            textSize = 44f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.rgb(72, 48, 75))
                setStroke(dp(1), Color.argb(45, 255, 255, 255))
            }
        }
        val avatarSize = if (compactIncomingLayout) 88 else 112
        callerSection.addView(avatar, LinearLayout.LayoutParams(dp(avatarSize), dp(avatarSize)))

        val title = TextView(this).apply {
            text = identity
            textSize = if (compactIncomingLayout) 29f else 34f
            setTextColor(Color.WHITE)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            gravity = Gravity.CENTER
            maxLines = 2
            setPadding(0, dp(if (compactIncomingLayout) 8 else 14), 0, dp(5))
        }
        callerSection.addView(title, LinearLayout.LayoutParams(-1, -2))

        val numberLabel = TextView(this).apply {
            text = if (contactName.isNotBlank() && number.isNotBlank()) number else "SIM call"
            textSize = 16f
            setTextColor(Color.rgb(205, 199, 205))
            gravity = Gravity.CENTER
        }
        callerSection.addView(numberLabel, LinearLayout.LayoutParams(-1, -2))
        root.addView(callerSection, LinearLayout.LayoutParams(-1, -2))

        // This flexible region absorbs remaining height on every screen size.
        root.addView(android.view.View(this), LinearLayout.LayoutParams(1, 0, 1f))

        val actions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        actions.addView(
            incomingAction("Decline", true, Color.rgb(220, 65, 61), !incomingActionPending) {
                val accepted = MainActivity.service?.rejectCurrentCall() == true
                if (accepted) {
                    incomingActionPending = true
                    renderIncomingCall()
                } else {
                    Toast.makeText(this, "Call is no longer ringing.", Toast.LENGTH_SHORT).show()
                }
            },
            LinearLayout.LayoutParams(0, -2, 1f)
        )
        actions.addView(
            incomingAction("Answer", false, Color.rgb(22, 171, 111), !incomingActionPending) {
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
        callerSection.alpha = 0f
        callerSection.translationY = -dp(12).toFloat()
        callerSection.animate().alpha(1f).translationY(0f).setDuration(260).start()
        actions.alpha = 0f
        actions.translationY = dp(18).toFloat()
        actions.animate().alpha(1f).translationY(0f).setDuration(320).start()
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
        setOnClickListener {
            if (enabled) {
                animate().cancel()
                scaleX = 0.94f
                scaleY = 0.94f
                animate().scaleX(1f).scaleY(1f).setDuration(160).start()
                action()
            }
        }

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
        val iconSize = if (compactIncomingLayout) 64 else 74
        addView(icon, LinearLayout.LayoutParams(dp(iconSize), dp(iconSize)))
        val caption = TextView(this@CallControlActivity).apply {
            text = label
            textSize = 14f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, dp(if (compactIncomingLayout) 8 else 12), 0, 0)
        }
        addView(caption, LinearLayout.LayoutParams(-1, -2))
    }

    private fun renderActiveCall() {
        val service = MainActivity.service
        val isHeld = state == android.telecom.Call.STATE_HOLDING
        val isMuted = service?.isMutedNow == true
        val isSpeaker = service?.isSpeakerEnabledNow == true
        val speakerSupported = service?.isSpeakerRouteSupportedNow == true
        val bluetoothEnabled = service?.isBluetoothEnabledNow == true
        window.statusBarColor = Color.rgb(9, 17, 15)
        window.navigationBarColor = Color.rgb(9, 17, 15)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(28), dp(24), dp(24))
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.rgb(9, 20, 17), Color.rgb(7, 13, 12), Color.rgb(12, 24, 19))
            )
        }
        val avatarText = TextView(this).apply {
            val identity = contactName.ifBlank { number }.ifBlank { "?" }
            text = identity.firstOrNull()?.uppercaseChar()?.toString() ?: "?"
            textSize = 38f
            setTextColor(Color.rgb(226, 255, 240))
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.rgb(25, 76, 55))
                setStroke(dp(1), Color.argb(110, 66, 211, 146))
            }
        }
        root.addView(avatarText, LinearLayout.LayoutParams(dp(104), dp(104)).apply {
            topMargin = dp(34)
        })

        val title = TextView(this).apply {
            text = contactName.ifBlank { if (number.isBlank()) "Unknown caller" else number }
            textSize = 29f
            setTextColor(Color.WHITE)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            gravity = Gravity.CENTER
            maxLines = 2
            setPadding(0, dp(22), 0, dp(5))
        }
        root.addView(title, LinearLayout.LayoutParams(-1, -2))

        val numberLabel = TextView(this).apply {
            text = number
            textSize = 15f
            setTextColor(Color.rgb(170, 181, 175))
            gravity = Gravity.CENTER
            visibility = if (contactName.isBlank() || number.isBlank()) android.view.View.GONE else android.view.View.VISIBLE
        }
        root.addView(numberLabel, LinearLayout.LayoutParams(-1, -2))

        val status = TextView(this).apply {
            text = when (state) {
                android.telecom.Call.STATE_DIALING -> "Calling…"
                android.telecom.Call.STATE_CONNECTING -> "Connecting…"
                android.telecom.Call.STATE_ACTIVE -> "Connected"
                android.telecom.Call.STATE_HOLDING -> "On hold"
                else -> "Call"
            }
            textSize = 15f
            setTextColor(Color.rgb(170, 181, 175))
            gravity = Gravity.CENTER
            setPadding(0, dp(8), 0, dp(18))
        }
        root.addView(status, LinearLayout.LayoutParams(-1, -2))
        root.addView(android.view.View(this), LinearLayout.LayoutParams(1, 0, 1f))

        val controls = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
        }
        val firstRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        firstRow.addView(button(if (isMuted) "Unmute" else "Mute", {
            MainActivity.service?.toggleMute()
            renderActiveCall()
        }, primary = isMuted), weightedParams())
        firstRow.addView(button("Keypad", { showDtmfPad() }), weightedParams())
        firstRow.addView(button(if (isSpeaker) "Speaker on" else "Speaker", {
            MainActivity.service?.toggleSpeaker()
            renderActiveCall()
        }, primary = isSpeaker, enabled = speakerSupported), weightedParams())
        controls.addView(firstRow)

        val secondRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        secondRow.addView(button(if (isHeld) "Resume" else "Hold", {
            MainActivity.service?.toggleHold()
            renderActiveCall()
        }, primary = isHeld), weightedParams())
        secondRow.addView(button("Record", {}, enabled = false), weightedParams())
        val routeService = MainActivity.service
        val routeAvailable = (routeService?.availableAudioRoutes()?.size ?: 0) > 1
        secondRow.addView(button(routeService?.audioRouteLabel ?: "Audio", {
            showAudioRouteChooser()
        }, primary = bluetoothEnabled, enabled = routeAvailable), weightedParams())
        controls.addView(secondRow)
        root.addView(controls, LinearLayout.LayoutParams(-1, -2))

        root.addView(android.view.View(this), LinearLayout.LayoutParams(1, 0, 1f))
        val endCall = Button(this).apply {
            text = "End call"
            isAllCaps = false
            textSize = 17f
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(32).toFloat()
                setColor(Color.rgb(211, 57, 57))
            }
            setOnClickListener { MainActivity.service?.endCurrentCall(); finish() }
        }
        root.addView(endCall, LinearLayout.LayoutParams(-1, dp(60)).apply {
            bottomMargin = dp(16)
        })

        val capabilityNote = TextView(this).apply {
            text = "Call recording and noise control aren't supported for this SIM call on this device."
            textSize = 11f
            setTextColor(Color.rgb(133, 148, 140))
            gravity = Gravity.CENTER
            setPadding(dp(8), 0, dp(8), dp(8))
        }
        root.addView(capabilityNote, LinearLayout.LayoutParams(-1, -2))
        setContentView(root)
    }

    private fun showAudioRouteChooser() {
        val service = MainActivity.service ?: return
        val routes = service.availableAudioRoutes()
        if (routes.isEmpty()) {
            Toast.makeText(this, "No alternate audio outputs are available.", Toast.LENGTH_SHORT).show()
            return
        }
        val selected = service.currentAudioRouteId()
        val labels = routes.map { it["label"].orEmpty() }.toTypedArray()
        val selectedIndex = routes.indexOfFirst { it["id"] == selected }.coerceAtLeast(0)
        AlertDialog.Builder(this)
            .setTitle("Audio output")
            .setSingleChoiceItems(labels, selectedIndex) { dialog, which ->
                val id = routes[which]["id"] ?: return@setSingleChoiceItems
                if (!service.selectAudioRoute(id)) {
                    Toast.makeText(this, "That audio output is no longer available.", Toast.LENGTH_SHORT).show()
                }
                dialog.dismiss()
                renderActiveCall()
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    private fun params(): LinearLayout.LayoutParams = LinearLayout.LayoutParams(-1, dp(52)).apply {
        topMargin = dp(10)
    }

    private fun weightedParams(): LinearLayout.LayoutParams = LinearLayout.LayoutParams(0, dp(70), 1f).apply {
        setMargins(dp(4), dp(8), dp(4), dp(8))
    }

    private fun dtmfKey(digit: String, letters: String, action: () -> Unit): TextView =
        TextView(this).apply {
            text = if (letters.isBlank()) digit else SpannableString("$digit\n$letters").apply {
                setSpan(RelativeSizeSpan(0.68f), digit.length + 1, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
            contentDescription = if (letters.isBlank()) digit else "$digit, $letters"
            textSize = 18f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setLineSpacing(0f, 0.78f)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.rgb(31, 51, 44))
                setStroke(dp(1), Color.argb(75, 66, 211, 146))
            }
            isClickable = true
            isFocusable = true
            setOnClickListener { action() }
        }

    private fun showDtmfPad() {
        val dialog = Dialog(this)
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(20), dp(16), dp(20), dp(16))
            background = GradientDrawable().apply {
                setColor(Color.rgb(17, 25, 23))
                cornerRadius = dp(26).toFloat()
                setStroke(dp(1), Color.argb(90, 66, 211, 146))
            }
        }
        val heading = TextView(this).apply {
            text = "Keypad"
            textSize = 20f
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dp(8))
        }
        panel.addView(heading, LinearLayout.LayoutParams(-1, -2))
        val entered = StringBuilder()
        val display = TextView(this).apply {
            textSize = 20f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dp(6))
        }
        panel.addView(display, LinearLayout.LayoutParams(-1, dp(30)))
        val digits = listOf("1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#")
        for (row in 0 until 4) {
            val line = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
            }
            for (column in 0 until 3) {
                val digit = digits[row * 3 + column]
                val letters = when (digit) {
                    "2" -> "ABC"
                    "3" -> "DEF"
                    "4" -> "GHI"
                    "5" -> "JKL"
                    "6" -> "MNO"
                    "7" -> "PQRS"
                    "8" -> "TUV"
                    "9" -> "WXYZ"
                    "0" -> "+"
                    else -> ""
                }
                val key = dtmfKey(digit, letters) {
                    entered.append(digit)
                    display.text = entered.toString()
                    MainActivity.service?.playDtmf(digit.first())
                    Handler(Looper.getMainLooper()).postDelayed(
                        { MainActivity.service?.stopDtmf() }, 180
                    )
                }
                line.addView(key, LinearLayout.LayoutParams(0, dp(68), 1f).apply {
                    setMargins(dp(5), dp(4), dp(5), dp(4))
                })
            }
            panel.addView(line)
        }
        panel.addView(button("Delete", {
            if (entered.isNotEmpty()) {
                entered.deleteCharAt(entered.length - 1)
                display.text = entered.toString()
            }
        }), LinearLayout.LayoutParams(-1, dp(46)).apply { topMargin = dp(8) })
        val done = TextView(this).apply {
            text = "Done"
            textSize = 16f
            setTextColor(green)
            gravity = Gravity.CENTER
            setPadding(0, dp(8), 0, 0)
            setOnClickListener { dialog.dismiss() }
        }
        panel.addView(done, LinearLayout.LayoutParams(-1, dp(40)))
        dialog.setContentView(panel)
        dialog.window?.setBackgroundDrawableResource(android.R.color.transparent)
        dialog.window?.setDimAmount(0.62f)
        dialog.show()
        dialog.window?.setLayout(
            (resources.displayMetrics.widthPixels * 0.88f).toInt(),
            WindowManager.LayoutParams.WRAP_CONTENT
        )
        panel.alpha = 0f
        panel.scaleX = 0.94f
        panel.scaleY = 0.94f
        panel.animate().alpha(1f).scaleX(1f).scaleY(1f)
            .setDuration(220).start()
    }
}