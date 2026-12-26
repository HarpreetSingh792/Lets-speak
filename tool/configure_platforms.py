#!/usr/bin/env python3
"""Configure generated Flutter projects for CallMind's Android Telecom bridge."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1] / "apps" / "mobile"
manifest = root / "android/app/src/main/AndroidManifest.xml"
if manifest.exists():
    content = manifest.read_text()
    for permission in ("RECORD_AUDIO", "CALL_PHONE", "READ_CONTACTS", "READ_CALL_LOG"):
        value = f'    <uses-permission android:name="android.permission.{permission}" />
'
        if f"android.permission.{permission}" not in content:
            content = content.replace("<application", value + "    <application", 1)
    content = re.sub(r'        <activity\s+android:name="[^"]*MainActivity".*?</activity>\s*', "", content, flags=re.S)
    activity = """        <activity android:name=".MainActivity" android:exported="true" android:launchMode="singleTop"
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true" android:windowSoftInputMode="adjustResize">
            <meta-data android:name="io.flutter.embedding.android.NormalTheme" android:resource="@style/NormalTheme" />
            <intent-filter><action android:name="android.intent.action.MAIN" /><category android:name="android.intent.category.LAUNCHER" /></intent-filter>
            <intent-filter><action android:name="android.intent.action.DIAL" /><category android:name="android.intent.category.DEFAULT" /></intent-filter>
            <intent-filter><action android:name="android.intent.action.DIAL" /><category android:name="android.intent.category.DEFAULT" /><data android:scheme="tel" /></intent-filter>
        </activity>
        <activity android:name=".telecom.CallControlActivity" android:exported="false" android:showWhenLocked="true" android:turnScreenOn="true" android:launchMode="singleTop" />
        <service android:name=".telecom.CallMindInCallService" android:permission="android.permission.BIND_INCALL_SERVICE" android:exported="true">
            <meta-data android:name="android.telecom.IN_CALL_SERVICE_UI" android:value="true" />
            <meta-data android:name="android.telecom.IN_CALL_SERVICE_CAR_MODE_UI" android:value="false" />
            <meta-data android:name="android.telecom.IN_CALL_SERVICE_RINGING" android:value="false" />
            <intent-filter><action android:name="android.telecom.InCallService" /></intent-filter>
        </service>
"""
    pos = content.find(">", content.find("<application")) + 1
    content = content[:pos] + "\n" + activity + content[pos:]
    manifest.write_text(content)

gradle = root / "android/app/build.gradle.kts"
if gradle.exists():
    content = gradle.read_text()
    content = re.sub(r'namespace\s*=\s*"[^"]+"', 'namespace = "com.callmind.app"', content)
    content = re.sub(r'applicationId\s*=\s*"[^"]+"', 'applicationId = "com.callmind.app"', content)
    content = content.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
    gradle.write_text(content)

plist = root / "ios/Runner/Info.plist"
if plist.exists():
    content = plist.read_text()
    if "NSMicrophoneUsageDescription" not in content:
        content = content.replace("</dict>", "    <key>NSMicrophoneUsageDescription</key>\n    <string>CallMind uses the microphone only when you start an in-app recording.</string>\n</dict>", 1)
        plist.write_text(content)
print("CallMind platform declarations configured.")
