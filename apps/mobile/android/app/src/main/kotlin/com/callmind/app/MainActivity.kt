package com.callmind.app

import android.app.AlertDialog
import android.media.AudioManager
import android.media.ToneGenerator
import java.io.ByteArrayOutputStream
import android.app.role.RoleManager
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.CallLog
import android.provider.ContactsContract
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.telecom.TelecomManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        var events: EventChannel.EventSink? = null
        var service: com.callmind.app.telecom.CallMindInCallService? = null
    }

    private var roleResult: MethodChannel.Result? = null
    private var dataPermissionResult: MethodChannel.Result? = null
    private var initialDialNumber: String? = null
    private var callLogObserver: ContentObserver? = null
    private var dialToneGenerator: ToneGenerator? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        captureDialIntent(intent)
        registerCallLogObserver()
        maybeRequestDefaultDialerOnFirstLaunch()
    }

    private fun registerCallLogObserver() {
        // READ_CALL_LOG is a runtime, hard-restricted permission on modern Android.
        // Registering the protected Call Log URI before permission is granted can throw
        // SecurityException during Activity.onCreate and prevent the app from launching.
        if (callLogObserver != null || Build.VERSION.SDK_INT >= 23 &&
            checkSelfPermission(android.Manifest.permission.READ_CALL_LOG) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED
        ) return

        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) {
                events?.success(mapOf("event" to "callLogChanged"))
            }
        }
        try {
            contentResolver.registerContentObserver(CallLog.Calls.CONTENT_URI, true, observer)
            callLogObserver = observer
        } catch (_: SecurityException) {
            // Call history is optional. Never let an unavailable permission crash startup.
            callLogObserver = null
        }
    }

    override fun onResume() {
        super.onResume()
        events?.success(mapOf("event" to "contactsChanged"))
        // Also picks up a permission granted later from Android App info.
        registerCallLogObserver()
    }

    override fun onDestroy() {
        callLogObserver?.let { contentResolver.unregisterContentObserver(it) }
        callLogObserver = null
        dialToneGenerator?.release()
        dialToneGenerator = null
        super.onDestroy()
    }

    private fun captureDialIntent(intent: Intent?) {
        if (intent?.action == Intent.ACTION_DIAL || intent?.action == Intent.ACTION_VIEW) {
            initialDialNumber = intent.data?.schemeSpecificPart
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureDialIntent(intent)
        initialDialNumber?.let { number ->
            events?.success(mapOf("event" to "dialIntent", "number" to number))
            initialDialNumber = null
        }
    }

    private fun isDefaultDialer(): Boolean {
        return (getSystemService(Context.TELECOM_SERVICE) as TelecomManager).defaultDialerPackage == packageName
    }

    private fun maybeRequestDefaultDialerOnFirstLaunch() {
        if (Build.VERSION.SDK_INT < 29 || isDefaultDialer()) return

        val preferences = getSharedPreferences("callmind_setup", Context.MODE_PRIVATE)
        if (preferences.getBoolean("default_dialer_prompt_shown", false)) return

        // Persist before showing UI so dismissing the prompt never creates a launch loop.
        preferences.edit().putBoolean("default_dialer_prompt_shown", true).apply()
        window.decorView.post {
            if (isFinishing || isDefaultDialer()) return@post
            AlertDialog.Builder(this)
                .setTitle("Make CallMind your phone app?")
                .setMessage(
                    "CallMind can handle your SIM dial pad and incoming/ongoing call screens " +
                        "when you choose it as your default Phone app. You can change this " +
                        "later in Android Settings."
                )
                .setNegativeButton("Not now", null)
                .setPositiveButton("Continue") { _, _ -> launchDialerRoleRequest(null) }
                .show()
        }
    }

    private fun launchDialerRoleRequest(result: MethodChannel.Result?) {
        if (Build.VERSION.SDK_INT < 29) {
            result?.error("UNSUPPORTED", "Dialer role requires Android 10 or later.", null)
            return
        }

        val roles = getSystemService(RoleManager::class.java)
        if (!roles.isRoleAvailable(RoleManager.ROLE_DIALER)) {
            result?.error("UNAVAILABLE", "Dialer role unavailable.", null)
        } else if (roles.isRoleHeld(RoleManager.ROLE_DIALER)) {
            result?.success(true)
        } else {
            roleResult = result
            startActivityForResult(roles.createRequestRoleIntent(RoleManager.ROLE_DIALER), 7313)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 7314) {
            dataPermissionResult?.success(mapOf(
                "contacts" to (checkSelfPermission(android.Manifest.permission.READ_CONTACTS) == android.content.pm.PackageManager.PERMISSION_GRANTED),
                "callLog" to (checkSelfPermission(android.Manifest.permission.READ_CALL_LOG) == android.content.pm.PackageManager.PERMISSION_GRANTED)
            ))
            dataPermissionResult = null
        }
        if (requestCode == 7313) {
            roleResult?.success(isDefaultDialer())
            roleResult = null
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7314) {
            dataPermissionResult?.success(mapOf(
                "contacts" to (checkSelfPermission(android.Manifest.permission.READ_CONTACTS) == android.content.pm.PackageManager.PERMISSION_GRANTED),
                "callLog" to (checkSelfPermission(android.Manifest.permission.READ_CALL_LOG) == android.content.pm.PackageManager.PERMISSION_GRANTED)
            ))
            dataPermissionResult = null
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        EventChannel(engine.dartExecutor.binaryMessenger, "callmind/telecom_events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink?) { events = sink }
            override fun onCancel(args: Any?) { events = null }
        })
        MethodChannel(engine.dartExecutor.binaryMessenger, "callmind/telecom").setMethodCallHandler { call, result ->
            when (call.method) {
                "isDefaultDialer" -> result.success(isDefaultDialer())
                "getInitialDialNumber" -> { result.success(initialDialNumber); initialDialNumber = null }
                "requestDefaultDialer" -> launchDialerRoleRequest(result)
                "requestDataPermissions" -> {
                    if (Build.VERSION.SDK_INT < 23) {
                        result.success(mapOf("contacts" to true, "callLog" to isDefaultDialer()))
                    } else {
                        val requestedPermissions = mutableListOf(android.Manifest.permission.READ_CONTACTS)
                        // READ_CALL_LOG is restricted on Android and should only
                        // be requested while this app is the user's default dialer.
                        if (isDefaultDialer()) {
                            requestedPermissions.add(android.Manifest.permission.READ_CALL_LOG)
                        }
                        val missing = requestedPermissions.filter {
                            checkSelfPermission(it) != android.content.pm.PackageManager.PERMISSION_GRANTED
                        }
                        if (missing.isEmpty()) {
                            result.success(mapOf(
                                "contacts" to (checkSelfPermission(android.Manifest.permission.READ_CONTACTS) == android.content.pm.PackageManager.PERMISSION_GRANTED),
                                "callLog" to (isDefaultDialer() && checkSelfPermission(android.Manifest.permission.READ_CALL_LOG) == android.content.pm.PackageManager.PERMISSION_GRANTED)
                            ))
                        } else {
                            dataPermissionResult = result
                            requestPermissions(missing.toTypedArray(), 7314)
                        }
                    }
                }
                "createContact" -> {
                    val number = call.argument<String>("number").orEmpty()
                    try {
                        val intent = Intent(Intent.ACTION_INSERT).apply {
                            type = ContactsContract.Contacts.CONTENT_TYPE
                            if (number.isNotBlank()) putExtra(ContactsContract.Intents.Insert.PHONE, number)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) { result.error("CONTACT_CREATE_FAILED", e.message, null) }
                }
                "editContact" -> {
                    val contactId = call.argument<String>("contactId").orEmpty()
                    if (contactId.isBlank()) result.error("INVALID_CONTACT", "A contact ID is required.", null)
                    else try {
                        val uri = Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_URI, contactId)
                        startActivity(Intent(Intent.ACTION_EDIT).apply {
                            setDataAndType(uri, ContactsContract.Contacts.CONTENT_ITEM_TYPE)
                        })
                        result.success(true)
                    } catch (e: Exception) { result.error("CONTACT_EDIT_FAILED", e.message, null) }
                }
                "getContactPhoto" -> {
                    val contactId = call.argument<String>("contactId").orEmpty()
                    if (contactId.isBlank()) {
                        result.success(null)
                    } else try {
                        val uri = Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_URI, contactId)
                        val stream = ContactsContract.Contacts.openContactPhotoInputStream(contentResolver, uri, true)
                        if (stream == null) {
                            result.success(null)
                        } else {
                            stream.use { input ->
                                val output = ByteArrayOutputStream()
                                input.copyTo(output)
                                result.success(output.toByteArray())
                            }
                        }
                    } catch (e: Exception) {
                        result.success(null)
                    }
                }
                "playDialTone" -> {
                    val digit = call.argument<String>("digit")?.firstOrNull()
                    val tone = when (digit) {
                        '0' -> ToneGenerator.TONE_DTMF_0
                        '1' -> ToneGenerator.TONE_DTMF_1
                        '2' -> ToneGenerator.TONE_DTMF_2
                        '3' -> ToneGenerator.TONE_DTMF_3
                        '4' -> ToneGenerator.TONE_DTMF_4
                        '5' -> ToneGenerator.TONE_DTMF_5
                        '6' -> ToneGenerator.TONE_DTMF_6
                        '7' -> ToneGenerator.TONE_DTMF_7
                        '8' -> ToneGenerator.TONE_DTMF_8
                        '9' -> ToneGenerator.TONE_DTMF_9
                        '*' -> ToneGenerator.TONE_DTMF_S
                        '#' -> ToneGenerator.TONE_DTMF_P
                        else -> null
                    }
                    if (tone == null) {
                        result.error("INVALID_DTMF", "Unsupported dial-pad digit.", null)
                    } else {
                        try {
                            if (dialToneGenerator == null) {
                                dialToneGenerator = ToneGenerator(AudioManager.STREAM_DTMF, 70)
                            }
                            dialToneGenerator?.startTone(tone, 110)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("DIAL_TONE_FAILED", e.message, null)
                        }
                    }
                }
                "stopDialTone" -> {
                    dialToneGenerator?.stopTone()
                    result.success(true)
                }
                "getContacts" -> {
                    try { result.success(PhoneDataProvider(this).contacts()) }
                    catch (e: SecurityException) { result.error("CONTACTS_PERMISSION", e.message, null) }
                    catch (e: Exception) { result.error("CONTACTS_READ_FAILED", e.message, null) }
                }
                "getRecentCalls" -> {
                    try { result.success(PhoneDataProvider(this).recentCalls()) }
                    catch (e: SecurityException) { result.error("CALL_LOG_PERMISSION", e.message, null) }
                    catch (e: Exception) { result.error("CALL_LOG_READ_FAILED", e.message, null) }
                }
                "placeVideoCall" -> {
                    val number = call.argument<String>("number")
                    if (number.isNullOrBlank()) result.error("INVALID_NUMBER", "A number is required.", null)
                    else try {
                        val extras = android.os.Bundle().apply {
                            putInt(TelecomManager.EXTRA_START_CALL_WITH_VIDEO_STATE, android.telecom.VideoProfile.STATE_BIDIRECTIONAL)
                        }
                        (getSystemService(Context.TELECOM_SERVICE) as TelecomManager)
                            .placeCall(Uri.fromParts("tel", number, null), extras)
                        result.success(true)
                    } catch (e: SecurityException) {
                        result.error("CALL_PERMISSION", "Call permission is required.", null)
                    } catch (e: Exception) {
                        result.error("VIDEO_CALL_UNAVAILABLE", e.message ?: "Video calling is unavailable for this number or SIM.", null)
                    }
                }
                "placeCall" -> {
                    val number = call.argument<String>("number")
                    if (number.isNullOrBlank()) result.error("INVALID_NUMBER", "A number is required.", null)
                    else try {
                        (getSystemService(Context.TELECOM_SERVICE) as TelecomManager).placeCall(Uri.fromParts("tel", number, null), android.os.Bundle())
                        result.success(true)
                    } catch (e: SecurityException) { result.error("CALL_PERMISSION", "Call permission is required.", null) }
                    catch (e: Exception) { result.error("CALL_FAILED", e.message, null) }
                }
                "answerCall" -> { service?.answerCurrentCall(); result.success(service != null) }
                "rejectCall" -> { service?.rejectCurrentCall(); result.success(service != null) }
                "endCall" -> { service?.endCurrentCall(); result.success(service != null) }
                "toggleHold" -> { service?.toggleHold(); result.success(service != null) }
                "toggleSpeaker" -> { service?.toggleSpeaker(); result.success(service != null) }
                "playDtmf" -> {
                    val digit = call.argument<String>("digit")?.firstOrNull()
                    if (digit == null) result.error("INVALID_DTMF", "A DTMF digit is required.", null)
                    else { service?.playDtmf(digit); result.success(service != null) }
                }
                "stopDtmf" -> { service?.stopDtmf(); result.success(service != null) }
                "setMuted" -> { service?.applyMute(call.argument<Boolean>("muted") ?: false); result.success(service != null) }
                else -> result.notImplemented()
            }
        }
    }
}
