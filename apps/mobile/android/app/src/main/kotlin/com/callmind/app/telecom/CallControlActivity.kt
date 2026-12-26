package com.callmind.app.telecom

import android.app.Activity
import android.os.Bundle
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import com.callmind.app.MainActivity

class CallControlActivity : Activity() {
    private lateinit var status: TextView
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(32, 48, 32, 48)
        }
        status = TextView(this).apply { text = "CallMind call"; textSize = 25f; gravity = Gravity.CENTER }
        layout.addView(status)
        layout.addView(Button(this).apply {
            text = "Answer"
            setOnClickListener { MainActivity.service?.answerCurrentCall(); status.text = "Call connected" }
        })
        layout.addView(Button(this).apply {
            text = "Mute / Unmute"
            setOnClickListener { MainActivity.service?.toggleMute() }
        })
        layout.addView(Button(this).apply {
            text = "End call"
            setOnClickListener { MainActivity.service?.endCurrentCall(); finish() }
        })
        setContentView(layout)
    }
}
