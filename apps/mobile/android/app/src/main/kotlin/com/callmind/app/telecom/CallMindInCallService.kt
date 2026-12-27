package com.callmind.app.telecom

import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.InCallService
import android.telecom.VideoProfile
import android.content.Intent
import com.callmind.app.MainActivity
import com.callmind.app.PhoneDataProvider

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

    override fun onCallAudioStateChanged(audioState: CallAudioState) {
        super.onCallAudioStateChanged(audioState)
        muted = audioState.isMuted
        speakerEnabled = audioState.route == CallAudioState.ROUTE_SPEAKER
        publish(active)
        showCallUi(active)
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
        val number = call.details.handle?.schemeSpecificPart.orEmpty()
        val contactName = try { PhoneDataProvider(this).lookupContactName(number) } catch (_: Exception) { null }
        val intent = Intent(this, CallControlActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra("number", number)
            putExtra("contactName", contactName.orEmpty())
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

    val isMutedNow: Boolean get() = muted
    val isSpeakerEnabledNow: Boolean get() = speakerEnabled
    val isSpeakerRouteSupportedNow: Boolean
        get() = ((callAudioState?.supportedRouteMask ?: 0) and CallAudioState.ROUTE_SPEAKER) != 0

    fun toggleMute() {
        if (active == null) return
        applyMute(!muted)
    }

    fun applyMute(value: Boolean) {
        if (active == null) return
        muted = value
        setMuted(value)
        publish(active)
        showCallUi(active)
    }

    fun toggleSpeaker() {
        val call = active ?: return
        val audio = callAudioState ?: return
        val speakerRoute = CallAudioState.ROUTE_SPEAKER
        if (!speakerEnabled && (audio.supportedRouteMask and speakerRoute) == 0) return
        val targetRoute = if (speakerEnabled) {
            if ((audio.supportedRouteMask and CallAudioState.ROUTE_EARPIECE) != 0) {
                CallAudioState.ROUTE_EARPIECE
            } else {
                audio.supportedRouteMask and -audio.supportedRouteMask
            }
        } else {
            speakerRoute
        }
        @Suppress("DEPRECATION")
        setAudioRoute(targetRoute)
        showCallUi(call)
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
