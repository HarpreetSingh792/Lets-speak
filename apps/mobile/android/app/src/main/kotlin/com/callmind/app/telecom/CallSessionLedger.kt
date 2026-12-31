package com.callmind.app.telecom

import android.telecom.Call
import java.util.IdentityHashMap

/**
 * Owns the live Telecom call set for one InCallService instance.
 *
 * A Call object is the platform identity; generated IDs remain stable for its
 * lifetime and are never derived from a phone number. This avoids treating a
 * late callback from an ended call as a new incoming call.
 */
internal class CallSessionLedger {
    private val sessions = LinkedHashMap<String, Call>()
    private val ids = IdentityHashMap<Call, String>()
    private var nextId = 1L

    val isEmpty: Boolean get() = sessions.isEmpty()

    fun add(call: Call): String {
        ids[call]?.let { return it }
        val id = "sim-call-" + nextId++
        sessions[id] = call
        ids[call] = id
        return id
    }

    fun remove(call: Call): Boolean {
        val id = ids.remove(call) ?: return false
        sessions.remove(id)
        return true
    }

    fun contains(call: Call): Boolean = ids.containsKey(call)

    fun idOf(call: Call): String? = ids[call]

    fun all(): List<Pair<String, Call>> = sessions.entries.map { it.key to it.value }

    fun ringingCall(): Call? = sessions.values.firstOrNull {
        it.state == Call.STATE_RINGING || it.state == Call.STATE_SIMULATED_RINGING
    }

    /**
     * Select the call that should own the visible controls. A ringing call
     * always wins; an active call wins after answer/swap. A preferred call is
     * retained only when Telecom reports no active or ringing session.
     */
    fun primaryCall(preferred: Call? = null): Call? {
        val live = sessions.values.filterNot {
            it.state == Call.STATE_DISCONNECTED || it.state == Call.STATE_DISCONNECTING
        }
        live.firstOrNull { it.state == Call.STATE_RINGING || it.state == Call.STATE_SIMULATED_RINGING }?.let {
            return it
        }
        live.firstOrNull { it.state == Call.STATE_ACTIVE }?.let { return it }
        preferred?.takeIf { it in live }?.let { return it }
        return live.firstOrNull { it.state == Call.STATE_DIALING || it.state == Call.STATE_CONNECTING }
            ?: live.firstOrNull { it.state == Call.STATE_HOLDING }
            ?: live.lastOrNull()
    }

    fun clear() {
        sessions.clear()
        ids.clear()
    }
}
