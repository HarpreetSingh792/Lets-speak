package com.callmind.app

import android.content.Context
import android.provider.CallLog
import android.provider.ContactsContract
import android.content.pm.PackageManager

/**
 * Adapter over the user's device contacts and call history.
 * Runtime permissions are requested by MainActivity before these methods run.
 */
class PhoneDataProvider(private val context: Context) {
    fun contacts(): List<Map<String, String>> {
        if (context.checkSelfPermission(android.Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) {
            throw SecurityException("Contacts permission has not been granted.")
        }

        val rows = mutableListOf<Map<String, String>>()
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER,
            ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
            ContactsContract.CommonDataKinds.Phone.PHOTO_THUMBNAIL_URI,
            ContactsContract.CommonDataKinds.Phone.STARRED
        )
        context.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            projection,
            null,
            null,
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} COLLATE NOCASE ASC"
        )?.use { cursor ->
            val nameIndex = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            val numberIndex = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.NUMBER)
            val idIndex = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.CONTACT_ID)
            val photoIndex = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.PHOTO_THUMBNAIL_URI)
            val starredIndex = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.STARRED)
            while (cursor.moveToNext() && rows.size < 1000) {
                val name = cursor.getString(nameIndex).orEmpty()
                val number = cursor.getString(numberIndex).orEmpty()
                if (number.isNotBlank()) rows.add(mapOf(
                    "id" to cursor.getString(idIndex).orEmpty(),
                    "name" to name,
                    "number" to number,
                    "photoUri" to cursor.getString(photoIndex).orEmpty(),
                    "starred" to (cursor.getInt(starredIndex) == 1).toString()
                ))
            }
        }
        return rows
    }

    fun lookupContactName(number: String): String? {
        if (number.isBlank() || context.checkSelfPermission(android.Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) return null
        val uri = android.net.Uri.withAppendedPath(
            ContactsContract.PhoneLookup.CONTENT_FILTER_URI, android.net.Uri.encode(number)
        )
        return context.contentResolver.query(
            uri,
            arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME),
            null, null, null
        )?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
    }

    fun recentCalls(): List<Map<String, Any>> {
        if (context.checkSelfPermission(android.Manifest.permission.READ_CALL_LOG) != PackageManager.PERMISSION_GRANTED) {
            throw SecurityException("Call history permission has not been granted.")
        }

        val rows = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            CallLog.Calls._ID,
            CallLog.Calls.CACHED_NAME,
            CallLog.Calls.NUMBER,
            CallLog.Calls.TYPE,
            CallLog.Calls.DATE,
            CallLog.Calls.DURATION,
            CallLog.Calls.PHONE_ACCOUNT_ID
        )
        context.contentResolver.query(
            CallLog.Calls.CONTENT_URI,
            projection,
            null,
            null,
            "${CallLog.Calls.DATE} DESC"
        )?.use { cursor ->
            val idIndex = cursor.getColumnIndexOrThrow(CallLog.Calls._ID)
            val nameIndex = cursor.getColumnIndexOrThrow(CallLog.Calls.CACHED_NAME)
            val numberIndex = cursor.getColumnIndexOrThrow(CallLog.Calls.NUMBER)
            val typeIndex = cursor.getColumnIndexOrThrow(CallLog.Calls.TYPE)
            val dateIndex = cursor.getColumnIndexOrThrow(CallLog.Calls.DATE)
            val durationIndex = cursor.getColumnIndexOrThrow(CallLog.Calls.DURATION)
            val accountIndex = cursor.getColumnIndexOrThrow(CallLog.Calls.PHONE_ACCOUNT_ID)
            while (cursor.moveToNext() && rows.size < 200) {
                val number = cursor.getString(numberIndex).orEmpty()
                val cachedName = cursor.getString(nameIndex).orEmpty()
                val resolvedName = cachedName.ifBlank { lookupContactName(number).orEmpty() }
                rows.add(mapOf(
                    "id" to cursor.getString(idIndex).orEmpty(),
                    "name" to resolvedName,
                    "number" to number,
                    "type" to cursor.getInt(typeIndex),
                    "date" to cursor.getLong(dateIndex),
                    "durationSeconds" to cursor.getLong(durationIndex),
                    "phoneAccountId" to cursor.getString(accountIndex).orEmpty()
                ))
            }
        }
        return rows
    }
}
