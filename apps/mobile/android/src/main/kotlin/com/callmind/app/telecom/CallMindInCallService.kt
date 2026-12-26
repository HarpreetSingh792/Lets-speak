package com.callmind.app.telecom

import android.telecom.Call
import android.telecom.InCallService
import com.callmind.app.MainActivity

class CallMindInCallService : InCallService() {
    private var active: Call? = null
    private val callback = object : Call.Callback() {
        override fun onStateChanged(call: Call, state: Int) = publish(call)
        override fun onDetailsChanged(call: Call, details: Call.Details) = publish(call)
    }
    override fun onCreate() { super.onCreate(); MainActivity.service = this }
    override fun onCallAdded(call: Call) {
        super.onCallAdded(call)
        active = call
        call.registerCallback(callback)
        publish(call)
    }
    override fun onCallRemoved(call: Call) {
        call.unregisterCallback(callback)
        if (active === call) active = calls.lastOrNull()
        publish(active)
        super.onCallRemoved(call)
    }
    private fun publish(call: Call?) {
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
    fun applyMute(muted: Boolean) { super.setMuted(muted) }
    override fun onDestroy() { if (MainActivity.service === this) MainActivity.service = null; super.onDestroy() }
}
