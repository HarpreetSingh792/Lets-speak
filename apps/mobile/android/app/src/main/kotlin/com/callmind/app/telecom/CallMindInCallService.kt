package com.callmind.app.telecom

import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.InCallService
import android.telecom.VideoProfile
import android.content.Intent
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Person
import android.app.PendingIntent
import android.content.Context
import android.os.Build
import android.os.OutcomeReceiver
import android.telecom.CallEndpoint
import android.telecom.CallEndpointException
import com.callmind.app.MainActivity
import com.callmind.app.PhoneDataProvider

class CallMindInCallService : InCallService() {
    private var active: Call? = null
    private var muted = false
    private var speakerEnabled = false
    private var currentEndpoint: CallEndpoint? = null
    private var availableEndpoints: List<CallEndpoint> = emptyList()

    private val notificationManager by lazy {
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    }

    companion object {
        private const val INCOMING_CHANNEL_ID = "callmind_incoming_calls"
        private const val INCOMING_NOTIFICATION_ID = 4101
        private const val ACTION_ANSWER = "com.callmind.app.action.ANSWER_CALL"
        private const val ACTION_DECLINE = "com.callmind.app.action.DECLINE_CALL"
    }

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
        createIncomingCallChannel()
    }

    override fun onCallEndpointChanged(callEndpoint: CallEndpoint) {
        super.onCallEndpointChanged(callEndpoint)
        currentEndpoint = callEndpoint
        speakerEnabled = callEndpoint.endpointType == CallEndpoint.TYPE_SPEAKER
        publish(active)
        showCallUi(active)
    }

    override fun onAvailableCallEndpointsChanged(callEndpoints: MutableList<CallEndpoint>) {
        super.onAvailableCallEndpointsChanged(callEndpoints)
        availableEndpoints = callEndpoints.toList()
        publish(active)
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
        notificationManager.cancel(INCOMING_NOTIFICATION_ID)
        publish(active)
        if (active != null) showCallUi(active) else showCallUi(call)
        super.onCallRemoved(call)
    }

    private fun createIncomingCallChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            INCOMING_CHANNEL_ID,
            "Incoming calls",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Full-screen alerts for incoming SIM calls handled by CallMind."
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setSound(null, null) // Telecom owns the call ringtone.
            enableVibration(false)
        }
        notificationManager.createNotificationChannel(channel)
    }

    private fun callActivityIntent(call: Call, number: String, contactName: String?): Intent =
        Intent(this, CallControlActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra("number", number)
            putExtra("contactName", contactName.orEmpty())
            putExtra("state", call.state)
        }

    private fun actionPendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(this, CallActionReceiver::class.java).setAction(action)
        return PendingIntent.getBroadcast(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun showIncomingCallNotification(call: Call, number: String, contactName: String?) {
        val fullScreenIntent = callActivityIntent(call, number, contactName)
        val fullScreenPendingIntent = PendingIntent.getActivity(
            this,
            INCOMING_NOTIFICATION_ID,
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val answerIntent = actionPendingIntent(ACTION_ANSWER, 4102)
        val declineIntent = actionPendingIntent(ACTION_DECLINE, 4103)
        val displayName = contactName?.takeIf { it.isNotBlank() } ?: number.ifBlank { "Unknown caller" }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, INCOMING_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }.setSmallIcon(android.R.drawable.sym_call_incoming)
            .setContentTitle(displayName)
            .setContentText("Incoming call")
            .setCategory(Notification.CATEGORY_CALL)
            .setPriority(Notification.PRIORITY_MAX)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setColor(android.graphics.Color.rgb(18, 167, 101))
            .setContentIntent(fullScreenPendingIntent)
            .setFullScreenIntent(fullScreenPendingIntent, true)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val person = Person.Builder().setName(displayName).setImportant(true).build()
            builder.setStyle(Notification.CallStyle.forIncomingCall(person, declineIntent, answerIntent))
        } else {
            builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "Decline", declineIntent)
            builder.addAction(android.R.drawable.sym_action_call, "Answer", answerIntent)
        }
        notificationManager.notify(INCOMING_NOTIFICATION_ID, builder.build())
    }

    private fun showCallUi(call: Call?) {
        if (call == null) return
        val number = call.details.handle?.schemeSpecificPart.orEmpty()
        val contactName = try { PhoneDataProvider(this).lookupContactName(number) } catch (_: Exception) { null }
        if (call.state == Call.STATE_RINGING) {
            showIncomingCallNotification(call, number, contactName)
        } else {
            notificationManager.cancel(INCOMING_NOTIFICATION_ID)
        }
        try {
            startActivity(callActivityIntent(call, number, contactName))
        } catch (_: Exception) {
            // Android may defer background activity launches; the full-screen call
            // notification above remains the system-supported incoming-call surface.
        }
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

    fun answerCurrentCall(): Boolean {
        val call = calls.firstOrNull { it.state == Call.STATE_RINGING } ?: active
        if (call == null || call.state != Call.STATE_RINGING) return false
        call.answer(VideoProfile.STATE_AUDIO_ONLY)
        return true
    }

    fun rejectCurrentCall(): Boolean {
        // Prefer the actual ringing call rather than a stale previously-active call.
        val call = calls.firstOrNull { it.state == Call.STATE_RINGING } ?: active
        if (call == null || call.state != Call.STATE_RINGING) return false
        call.reject(false, null)
        return true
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
        get() = if (Build.VERSION.SDK_INT >= 34) {
            availableEndpoints.any { it.endpointType == CallEndpoint.TYPE_SPEAKER }
        } else {
            ((callAudioState?.supportedRouteMask ?: 0) and CallAudioState.ROUTE_SPEAKER) != 0
        }

    val isBluetoothRouteSupportedNow: Boolean
        get() = if (Build.VERSION.SDK_INT >= 34) {
            availableEndpoints.any { it.endpointType == CallEndpoint.TYPE_BLUETOOTH }
        } else {
            ((callAudioState?.supportedRouteMask ?: 0) and CallAudioState.ROUTE_BLUETOOTH) != 0
        }

    val shouldUseProximityNow: Boolean
        get() = if (Build.VERSION.SDK_INT >= 34) {
            currentEndpoint?.endpointType == CallEndpoint.TYPE_EARPIECE
        } else {
            (callAudioState?.route ?: 0) == CallAudioState.ROUTE_EARPIECE
        }

    val isBluetoothEnabledNow: Boolean
        get() = if (Build.VERSION.SDK_INT >= 34) {
            currentEndpoint?.endpointType == CallEndpoint.TYPE_BLUETOOTH
        } else {
            (callAudioState?.route ?: 0) == CallAudioState.ROUTE_BLUETOOTH
        }

    fun requestAudioRoute(routeType: Int): Boolean {
        if (active == null) return false
        if (Build.VERSION.SDK_INT >= 34) {
            val endpoint = availableEndpoints.firstOrNull { it.endpointType == routeType } ?: return false
            requestCallEndpointChange(
                endpoint,
                mainExecutor,
                object : OutcomeReceiver<Void, CallEndpointException> {
                    override fun onResult(result: Void?) {
                        currentEndpoint = endpoint
                        speakerEnabled = endpoint.endpointType == CallEndpoint.TYPE_SPEAKER
                        publish(active)
                        showCallUi(active)
                    }

                    override fun onError(error: CallEndpointException) {
                        publish(active)
                    }
                }
            )
            return true
        }

        val legacyRoute = when (routeType) {
            CallEndpoint.TYPE_EARPIECE -> CallAudioState.ROUTE_EARPIECE
            CallEndpoint.TYPE_SPEAKER -> CallAudioState.ROUTE_SPEAKER
            CallEndpoint.TYPE_BLUETOOTH -> CallAudioState.ROUTE_BLUETOOTH
            CallEndpoint.TYPE_WIRED_HEADSET -> CallAudioState.ROUTE_WIRED_HEADSET
            else -> return false
        }
        val supported = callAudioState?.supportedRouteMask ?: 0
        if ((supported and legacyRoute) == 0) return false
        @Suppress("DEPRECATION")
        setAudioRoute(legacyRoute)
        return true
    }

    fun toggleBluetooth(): Boolean {
        val target = if (isBluetoothEnabledNow) CallEndpoint.TYPE_EARPIECE else CallEndpoint.TYPE_BLUETOOTH
        return requestAudioRoute(target)
    }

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
        val target = if (speakerEnabled) CallEndpoint.TYPE_EARPIECE else CallEndpoint.TYPE_SPEAKER
        requestAudioRoute(target)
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
