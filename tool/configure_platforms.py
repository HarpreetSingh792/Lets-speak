#!/usr/bin/env python3
"""Configure generated Flutter projects for CallMind's Android Telecom bridge."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1] / "apps" / "mobile"
manifest = root / "android/app/src/main/AndroidManifest.xml"

if manifest.exists():
    content = manifest.read_text(encoding="utf-8")

    # Keep this script safe to run repeatedly in every CI job.
    content = re.sub(
        r'\s*<uses-permission android:name="android\.permission\.(?:RECORD_AUDIO|CALL_PHONE|READ_CONTACTS|READ_CALL_LOG|POST_NOTIFICATIONS|USE_FULL_SCREEN_INTENT|WAKE_LOCK)"\s*/>',
        "",
        content,
    )
    permissions = "".join(
        f'    <uses-permission android:name="android.permission.{permission}" />\n'
        for permission in ("RECORD_AUDIO", "CALL_PHONE", "READ_CONTACTS", "READ_CALL_LOG", "POST_NOTIFICATIONS", "USE_FULL_SCREEN_INTENT", "WAKE_LOCK")
    )
    content = content.replace("<application", permissions + "    <application", 1)

    # Remove the Flutter activity and CallMind Telecom declarations before reinserting.
    content = re.sub(
        r'\s*<activity\s+android:name="[^"]*MainActivity".*?</activity>',
        "",
        content,
        flags=re.S,
    )
    content = re.sub(
        r'\s*<activity\s+android:name="[^"]*CallControlActivity".*?</activity>',
        "",
        content,
        flags=re.S,
    )
    content = re.sub(
        r'\s*<service\s+android:name="[^"]*CallMindInCallService".*?</service>',
        "",
        content,
        flags=re.S,
    )
    content = re.sub(
        r'\s*<receiver\s+android:name="[^"]*CallActionReceiver".*?</receiver>',
        "",
        content,
        flags=re.S,
    )

    declarations = """        <activity android:name=".MainActivity" android:exported="true" android:launchMode="singleTop"
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true" android:windowSoftInputMode="adjustResize">
            <meta-data android:name="io.flutter.embedding.android.NormalTheme" android:resource="@style/NormalTheme" />
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
            <!-- Android's DIALER role requires both generic DIAL and tel-scheme DIAL filters. -->
            <intent-filter>
                <action android:name="android.intent.action.DIAL" />
                <category android:name="android.intent.category.DEFAULT" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.DIAL" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:scheme="tel" />
            </intent-filter>
        </activity>
        <activity android:name=".telecom.CallControlActivity" android:exported="false"
            android:showWhenLocked="true" android:turnScreenOn="true" android:launchMode="singleTop" />
        <receiver android:name=".telecom.CallActionReceiver" android:exported="false" />
        <service android:name=".telecom.CallMindInCallService"
            android:permission="android.permission.BIND_INCALL_SERVICE" android:exported="true">
            <meta-data android:name="android.telecom.IN_CALL_SERVICE_UI" android:value="true" />
            <meta-data android:name="android.telecom.IN_CALL_SERVICE_CAR_MODE_UI" android:value="false" />
            <meta-data android:name="android.telecom.IN_CALL_SERVICE_RINGING" android:value="false" />
            <intent-filter>
                <action android:name="android.telecom.InCallService" />
            </intent-filter>
        </service>
"""
    application_open = content.find("<application")
    if application_open == -1:
        raise RuntimeError("Generated AndroidManifest.xml has no <application> element.")
    insertion_point = content.find(">", application_open) + 1
    content = content[:insertion_point] + "\n" + declarations + content[insertion_point:]
    manifest.write_text(content, encoding="utf-8")

gradle = root / "android/app/build.gradle.kts"
if gradle.exists():
    content = gradle.read_text(encoding="utf-8")
    content = re.sub(r'namespace\s*=\s*"[^"]+"', 'namespace = "com.callmind.app"', content)
    content = re.sub(r'applicationId\s*=\s*"[^"]+"', 'applicationId = "com.callmind.app"', content)
    content = content.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
    gradle.write_text(content, encoding="utf-8")

plist = root / "ios/Runner/Info.plist"
if plist.exists():
    content = plist.read_text(encoding="utf-8")
    if "NSMicrophoneUsageDescription" not in content:
        content = content.replace(
            "</dict>",
            "    <key>NSMicrophoneUsageDescription</key>\n"
            "    <string>CallMind uses the microphone only when you start an in-app recording.</string>\n"
            "</dict>",
            1,
        )
        plist.write_text(content, encoding="utf-8")

print("CallMind platform declarations configured.")
