package com.callmind.app.telecom

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class CallActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            "com.callmind.app.action.ANSWER_CALL" -> CallMindInCallService.currentService()?.answerCurrentCall()
            "com.callmind.app.action.DECLINE_CALL" -> CallMindInCallService.currentService()?.rejectCurrentCall()
        }
    }
}
