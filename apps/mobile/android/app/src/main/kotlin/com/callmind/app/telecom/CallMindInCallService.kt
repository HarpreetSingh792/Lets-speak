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
import android.os.PowerManager
import android.os.OutcomeReceiver
import android.telecom.CallEndpoint
import android.telecom.CallEndpointException
import com.callmind.app.MainActivity
import com.callmind.app.PhoneDataProvider

class CallMindInCallService : InCallService() {
    private val sessions = CallSessionLedger()
    private var active: Call? = null
    private var pocketGuard = false
    private var muted = false
    private var speakerEnabled = false
    private var currentEndpoint: CallEndpoint? = null
    private var availableEndpoints: List<CallEndpoint> = emptyList()
    private var proximityWakeLock: PowerManager.WakeLock? = null

    private val notificationManager by lazy {
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    }

    companion object {
        private const val INCOMING_CHANNEL_ID = "callmind_incoming_calls"
        private const val INCOMING_NOTIFICATION_ID = 4101
        private const val ACTION_ANSWER = "com.callmind.app.action.ANSWER_CALL"
        private const val ACTION_DECLINE = "com.callmind.app.action.DECLINE_CALL"
        const val ACTION_CALL_ENDED = "com.callmind.app.action.CALL_ENDED"
    }

    private val callback = object : Call.Callback() {
        override fun onStateChanged(call: Call, state: Int) {
            if (!sessions.contains(call)) return
            active = sessions.primaryCall(active)
            publish(active)
            updateProximityWakeLock(active)
            if (call === active && state != Call.STATE_DISCONNECTED &&
                state != Call.STATE_DISCONNECTING
            ) {
                showCallUi(call)
            } else if (active == null) {
                notificationManager.cancel(INCOMING_NOTIFICATION_ID)
                sendCallEnded()
            }
        }

        override fun onDetailsChanged(call: Call, details: Call.Details) {
            if (!sessions.contains(call)) return
            active = sessions.primaryCall(active)
            publish(active)
            if (call === active && call.state != Call.STATE_DISCONNECTED &&
                call.state != Call.STATE_DISCONNECTING
            ) showCallUi(call)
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
        updateProximityWakeLock(active)
        showCallUi(active)
    }

    override fun onAvailableCallEndpointsChanged(callEndpoints: MutableList<CallEndpoint>) {
        super.onAvailableCallEndpointsChanged(callEndpoints)
        availableEndpoints = callEndpoints.toList()
        currentEndpoint = currentEndpoint?.takeIf { current -> callEndpoints.any { it.identifier == current.identifier } }
        publish(active)
        updateProximityWakeLock(active)
    }

    override fun onCallAudioStateChanged(audioState: CallAudioState) {
        super.onCallAudioStateChanged(audioState)
        muted = audioState.isMuted
        speakerEnabled = audioState.route == CallAudioState.ROUTE_SPEAKER
        publish(active)
        updateProximityWakeLock(active)
        showCallUi(active)
    }

    override fun onCallAdded(call: Call) {
        super.onCallAdded(call)
        if (sessions.isEmpty) {
            pocketGuard = !(getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive
        }
        sessions.add(call)
        call.registerCallback(callback)
        active = sessions.primaryCall(active)
        publish(active)
        updateProximityWakeLock(active)
        if (active === call) showCallUi(call)
    }

    override fun onCallRemoved(call: Call) {
        call.unregisterCallback(callback)
        sessions.remove(call)
        active = sessions.primaryCall(active)
        if (sessions.ringingCall() == null) notificationManager.cancel(INCOMING_NOTIFICATION_ID)
        publish(active)
        updateProximityWakeLock(active)
        if (active != null) showCallUi(active) else sendCallEnded()
        if (sessions.isEmpty) pocketGuard = false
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

    private fun sendCallEnded() {
        sendBroadcast(Intent(ACTION_CALL_ENDED).setPackage(packageName))
    }

    private fun showCallUi(call: Call?) {
        if (call == null) {
            notificationManager.cancel(INCOMING_NOTIFICATION_ID)
            sendCallEnded()
            return
        }
        // A callback from a held/ended secondary call must never replace the selected call screen.
        if (call !== active) return
        if (call.state == Call.STATE_DISCONNECTED || call.state == Call.STATE_DISCONNECTING) {
            notificationManager.cancel(INCOMING_NOTIFICATION_ID)
            if (sessions.primaryCall(call) == null) sendCallEnded()
            return
        }
        val number = call.details.handle?.schemeSpecificPart.orEmpty()
        val contactName = try { PhoneDataProvider(this).lookupContactName(number) } catch (_: Exception) { null }
        if (call.state == Call.STATE_RINGING || call.state == Call.STATE_SIMULATED_RINGING) {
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
            Call.STATE_RINGING, Call.STATE_SIMULATED_RINGING -> "ringing"
            Call.STATE_DIALING, Call.STATE_CONNECTING -> "dialing"
            Call.STATE_ACTIVE -> "active"
            Call.STATE_HOLDING -> "holding"
            Call.STATE_DISCONNECTING -> "disconnecting"
            Call.STATE_DISCONNECTED -> "disconnected"
            else -> "idle"
        }
        val callRows = sessions.all().map { (id, item) ->
            mapOf(
                "id" to id,
                "state" to callStateName(item.state),
                "number" to item.details.handle?.schemeSpecificPart.orEmpty(),
                "isIncoming" to (item.details.callDirection == Call.Details.DIRECTION_INCOMING),
                "connectTimeMillis" to item.details.connectTimeMillis,
                "canHold" to item.details.can(Call.Details.CAPABILITY_HOLD),
                "isConference" to item.details.hasProperty(Call.Details.PROPERTY_CONFERENCE),
            )
        }
        MainActivity.events?.success(
            mapOf(
                "state" to state,
                "callId" to call?.let(sessions::idOf),
                "calls" to callRows,
                "number" to call?.details?.handle?.schemeSpecificPart.orEmpty(),
                "isIncoming" to (call?.state == Call.STATE_RINGING ||
                    call?.state == Call.STATE_SIMULATED_RINGING),
                "isMuted" to muted,
                "speakerEnabled" to speakerEnabled,
                "audioRoute" to currentAudioRouteId(),
                "audioRoutes" to availableAudioRoutes(),
            )
        )
    }

    private fun callStateName(value: Int): String = when (value) {
        Call.STATE_RINGING, Call.STATE_SIMULATED_RINGING -> "ringing"
        Call.STATE_DIALING -> "dialing"
        Call.STATE_CONNECTING -> "connecting"
        Call.STATE_ACTIVE -> "active"
        Call.STATE_HOLDING -> "holding"
        Call.STATE_DISCONNECTING -> "disconnecting"
        Call.STATE_DISCONNECTED -> "disconnected"
        Call.STATE_SELECT_PHONE_ACCOUNT -> "selectPhoneAccount"
        else -> "unknown"
    }

    private fun updateProximityWakeLock(call: Call?) {
        val earpieceSelected = if (Build.VERSION.SDK_INT >= 34) {
            currentEndpoint?.endpointType == CallEndpoint.TYPE_EARPIECE
        } else {
            (callAudioState?.route ?: 0) == CallAudioState.ROUTE_EARPIECE
        }
        val ringingPocketGuard = sessions.ringingCall() != null && pocketGuard
        val liveEarpieceCall = call != null && earpieceSelected &&
            call.state in setOf(Call.STATE_ACTIVE, Call.STATE_DIALING, Call.STATE_CONNECTING)
        if (!ringingPocketGuard && !liveEarpieceCall) {
            releaseProximityWakeLock()
            return
        }
        if (proximityWakeLock?.isHeld == true) return
        try {
            val power = getSystemService(Context.POWER_SERVICE) as PowerManager
            proximityWakeLock = power.newWakeLock(
                PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "CallMind:Proximity"
            ).apply { setReferenceCounted(false); acquire() }
        } catch (_: Exception) { proximityWakeLock = null }
    }

    private fun releaseProximityWakeLock() {
        try { proximityWakeLock?.takeIf { it.isHeld }?.release() }
        catch (_: RuntimeException) { }
        finally { proximityWakeLock = null }
    }

    fun answerCurrentCall(): Boolean {
        val call = sessions.ringingCall() ?: return false
        call.answer(VideoProfile.STATE_AUDIO_ONLY)
        return true
    }

    fun rejectCurrentCall(): Boolean {
        val call = sessions.ringingCall() ?: return false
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

    /** Current and available Telecom audio outputs, including actual Bluetooth device names. */
    fun availableAudioRoutes(): List<Map<String, String>> {
        if (Build.VERSION.SDK_INT >= 34) {
            return availableEndpoints.map { endpoint ->
                mapOf(
                    "id" to endpoint.identifier.toString(),
                    "label" to endpoint.endpointName.toString(),
                    "type" to endpointTypeName(endpoint.endpointType),
                )
            }
        }
        val state = callAudioState ?: return emptyList()
        val legacy = listOf(
            CallAudioState.ROUTE_EARPIECE to "Phone",
            CallAudioState.ROUTE_SPEAKER to "Speaker",
            CallAudioState.ROUTE_BLUETOOTH to "Bluetooth",
            CallAudioState.ROUTE_WIRED_HEADSET to "Wired headset",
        )
        return legacy.filter { (mask, _) -> state.supportedRouteMask and mask != 0 }.map { (mask, label) ->
            mapOf("id" to "legacy:" + mask, "label" to label, "type" to label.lowercase())
        }
    }

    fun currentAudioRouteId(): String? = if (Build.VERSION.SDK_INT >= 34) {
        currentEndpoint?.identifier?.toString()
    } else {
        callAudioState?.route?.let { "legacy:" + it }
    }

    val audioRouteLabel: String
        get() = if (Build.VERSION.SDK_INT >= 34) {
            when (currentEndpoint?.endpointType) {
                CallEndpoint.TYPE_SPEAKER -> "Speaker"
                CallEndpoint.TYPE_BLUETOOTH -> "Bluetooth"
                CallEndpoint.TYPE_WIRED_HEADSET -> "Headset"
                else -> "Phone"
            }
        } else {
            when (callAudioState?.route) {
                CallAudioState.ROUTE_SPEAKER -> "Speaker"
                CallAudioState.ROUTE_BLUETOOTH -> "Bluetooth"
                CallAudioState.ROUTE_WIRED_HEADSET -> "Headset"
                else -> "Phone"
            }
        }

    fun selectAudioRoute(id: String): Boolean {
        if (Build.VERSION.SDK_INT >= 34) {
            val endpoint = availableEndpoints.firstOrNull { it.identifier.toString() == id } ?: return false
            requestCallEndpointChange(
                endpoint,
                mainExecutor,
                object : OutcomeReceiver<Void, CallEndpointException> {
                    override fun onResult(result: Void?) {
                        currentEndpoint = endpoint
                        speakerEnabled = endpoint.endpointType == CallEndpoint.TYPE_SPEAKER
                        publish(active)
                        updateProximityWakeLock(active)
                    }
                    override fun onError(error: CallEndpointException) {
                        publish(active)
                    }
                }
            )
            return true
        }
        val mask = id.removePrefix("legacy:").toIntOrNull() ?: return false
        val supported = callAudioState?.supportedRouteMask ?: 0
        if (supported and mask == 0) return false
        @Suppress("DEPRECATION")
        setAudioRoute(mask)
        return true
    }

    private fun endpointTypeName(type: Int): String = when (type) {
        CallEndpoint.TYPE_EARPIECE -> "earpiece"
        CallEndpoint.TYPE_SPEAKER -> "speaker"
        CallEndpoint.TYPE_BLUETOOTH -> "bluetooth"
        CallEndpoint.TYPE_WIRED_HEADSET -> "wiredHeadset"
        else -> "other"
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
        releaseProximityWakeLock()
        sessions.all().forEach { (_, call) -> call.unregisterCallback(callback) }
        sessions.clear()
        active = null
        if (MainActivity.service === this) MainActivity.service = null
        super.onDestroy()
    }
}
