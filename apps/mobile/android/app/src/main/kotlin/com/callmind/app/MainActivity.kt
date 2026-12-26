package com.callmind.app

import android.app.role.RoleManager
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
            roleResult?.success((getSystemService(Context.TELECOM_SERVICE) as TelecomManager).defaultDialerPackage == packageName)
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
                "isDefaultDialer" -> result.success((getSystemService(Context.TELECOM_SERVICE) as TelecomManager).defaultDialerPackage == packageName)
                "requestDefaultDialer" -> {
                    if (Build.VERSION.SDK_INT < 29) result.error("UNSUPPORTED", "Dialer role requires Android 10 or later.", null)
                    else {
                        val roles = getSystemService(RoleManager::class.java)
                        if (!roles.isRoleAvailable(RoleManager.ROLE_DIALER)) result.error("UNAVAILABLE", "Dialer role unavailable.", null)
                        else if (roles.isRoleHeld(RoleManager.ROLE_DIALER)) result.success(true)
                        else { roleResult = result; startActivityForResult(roles.createRequestRoleIntent(RoleManager.ROLE_DIALER), 7313) }
                    }
                }
                "requestDataPermissions" -> {
                    if (Build.VERSION.SDK_INT < 23) result.success(mapOf("contacts" to true, "callLog" to true))
                    else {
                        val missing = arrayOf(android.Manifest.permission.READ_CONTACTS, android.Manifest.permission.READ_CALL_LOG)
                            .filter { checkSelfPermission(it) != android.content.pm.PackageManager.PERMISSION_GRANTED }
                        if (missing.isEmpty()) result.success(mapOf("contacts" to true, "callLog" to true))
                        else { dataPermissionResult = result; requestPermissions(missing.toTypedArray(), 7314) }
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
                "endCall" -> { service?.endCurrentCall(); result.success(service != null) }
                "setMuted" -> { service?.applyMute(call.argument<Boolean>("muted") ?: false); result.success(service != null) }
                else -> result.notImplemented()
            }
        }
    }
}
