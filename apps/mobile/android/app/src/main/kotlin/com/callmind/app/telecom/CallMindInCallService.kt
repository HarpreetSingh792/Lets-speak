package com.callmind.app.telecom

import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.InCallService
import android.telecom.VideoProfile
import android.content.Intent
import com.callmind.app.MainActivity

class CallMindInCallService : InCallService() {
    private var active: Call? = null
    private var muted = false
    private var speakerEnabled = false

    private val callback = object : Call.Callback() {
        override fun onStateChanged(call: Call, state: Int) {
            if (call === active) publish(call)
            showCallUi(call)
        }
        override fun onDetailsChanged(call: Call, details: Call.Details) {
            if (call === active) publish(call)
        }
    }

    override fun onCreate() {
        super.onCreate()
        MainActivity.service = this
    }

    override fun onCallAdded(call: Call) {
        super.onCallAdded(call)
        active = call
        call.registerCallback(callback)
        publish(call)
        showCallUi(call)
    }

    override fun onCallRemoved(call: Call) {
        call.unregisterCallback(callback)
        if (active === call) active = calls.lastOrNull()
        publish(active)
        if (active != null) showCallUi(active) else showCallUi(call)
        super.onCallRemoved(call)
    }

    private fun showCallUi(call: Call?) {
        if (call == null) return
        val intent = Intent(this, CallControlActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra("number", call.details.handle?.schemeSpecificPart.orEmpty())
            putExtra("state", call.state)
        }
        startActivity(intent)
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
        MainActivity.events?.success(
            mapOf(
                "state" to state,
                "number" to call?.details?.handle?.schemeSpecificPart.orEmpty(),
                "isIncoming" to (call?.state == Call.STATE_RINGING),
                "isMuted" to muted,
                "speakerEnabled" to speakerEnabled
            )
        )
    }

    fun answerCurrentCall() {
        active?.answer(VideoProfile.STATE_AUDIO_ONLY)
    }

    fun rejectCurrentCall() {
        active?.reject(false, null)
    }

    fun endCurrentCall() {
        active?.disconnect()
    }

    fun holdCurrentCall() {
        active?.hold()
    }

    fun unholdCurrentCall() {
        active?.unhold()
    }

    fun toggleHold() {
        val call = active ?: return
        if (call.state == Call.STATE_HOLDING) call.unhold() else call.hold()
    }

    fun toggleMute() {
        muted = !muted
        setMuted(muted)
        publish(active)
    }

    fun applyMute(value: Boolean) {
        muted = value
        setMuted(value)
        publish(active)
    }

    fun toggleSpeaker() {
        speakerEnabled = !speakerEnabled
        @Suppress("DEPRECATION")
        setAudioRoute(if (speakerEnabled) CallAudioState.ROUTE_SPEAKER else CallAudioState.ROUTE_EARPIECE)
        publish(active)
    }

    fun playDtmf(digit: Char) {
        active?.playDtmfTone(digit)
    }

    fun stopDtmf() {
        active?.stopDtmfTone()
    }

    override fun onDestroy() {
        calls.forEach { it.unregisterCallback(callback) }
        if (MainActivity.service === this) MainActivity.service = null
        super.onDestroy()
    }
}
