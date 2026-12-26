package com.callmind.app.telecom

import android.telecom.Call
import android.telecom.InCallService
import com.callmind.app.MainActivity\nimport android.content.Intent

class CallMindInCallService : InCallService() {
    private var active: Call? = null
    private val callback = object : Call.Callback() {
        override fun onStateChanged(call: Call, state: Int) { publish(call); showCallUi(call) }
        override fun onDetailsChanged(call: Call, details: Call.Details) = publish(call)
    }
    override fun onCreate() { super.onCreate(); MainActivity.service = this }
    override fun onCallAdded(call: Call) {
        super.onCallAdded(call)
        active = call
        call.registerCallback(callback)
        publish(call)\n        showCallUi(call)
    }
    override fun onCallRemoved(call: Call) {
        call.unregisterCallback(callback)
        if (active === call) active = calls.lastOrNull()
        publish(active)
        super.onCallRemoved(call)
    }
    private fun showCallUi(call: Call?) {\n        if (call == null || call.state == Call.STATE_DISCONNECTED) return\n        val intent = Intent(this, CallControlActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)\n        startActivity(intent)\n    }\n    private fun publish(call: Call?) {
        val state = when (call?.state) {
            Call.STATE_RINGING -> "ringing"
            Call.STATE_DIALING, Call.STATE_CONNECTING -> "dialing"
            Call.STATE_ACTIVE -> "active"
            Call.STATE_HOLDING -> "holding"
            Call.STATE_DISCONNECTED -> "disconnected"
            else -> "idle"
        }
        MainActivity.events?.success(mapOf("state" to state, "number" to call?.details?.handle?.schemeSpecificPart.orEmpty(), "isIncoming" to (call?.state == Call.STATE_RINGING)))
    }
    fun answerCurrentCall() { active?.answer(android.telecom.VideoProfile.STATE_AUDIO_ONLY) }
    fun endCurrentCall() { active?.disconnect() }
    private var muted = false\n    fun toggleMute() { muted = !muted; super.setMuted(muted) }\n    fun applyMute(value: Boolean) { muted = value; super.setMuted(value) }
    override fun onDestroy() { if (MainActivity.service === this) MainActivity.service = null; super.onDestroy() }
}
