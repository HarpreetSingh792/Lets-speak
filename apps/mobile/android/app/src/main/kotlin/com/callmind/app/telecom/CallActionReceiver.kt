package com.callmind.app.telecom

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.callmind.app.MainActivity

class CallActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            "com.callmind.app.action.ANSWER_CALL" -> MainActivity.service?.answerCurrentCall()
            "com.callmind.app.action.DECLINE_CALL" -> MainActivity.service?.rejectCurrentCall()
        }
    }
}
