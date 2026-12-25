#!/usr/bin/env python3
"""Apply microphone permission declarations after Flutter generates platforms."""
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "apps" / "mobile"

manifest = root / "android/app/src/main/AndroidManifest.xml"
if manifest.exists():
    text = manifest.read_text()
    permission = '    <uses-permission android:name="android.permission.RECORD_AUDIO" />\n'
    if "android.permission.RECORD_AUDIO" not in text:
        marker = "<application"
        text = text.replace(marker, permission + "    " + marker, 1)
        manifest.write_text(text)

gradle_kts = root / "android/app/build.gradle.kts"
gradle_groovy = root / "android/app/build.gradle"
for gradle in (gradle_kts, gradle_groovy):
    if gradle.exists():
        text = gradle.read_text()
        if gradle.suffix == ".kts":
            text = text.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
        else:
            text = text.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 23")
        gradle.write_text(text)

plist = root / "ios/Runner/Info.plist"
if plist.exists():
    text = plist.read_text()
    key = "<key>NSMicrophoneUsageDescription</key>"
    if key not in text:
        entry = (
            "    <key>NSMicrophoneUsageDescription</key>\n"
            "    <string>CallMind uses the microphone only when you start an in-app recording.</string>\n"
        )
        text = text.replace("</dict>", entry + "</dict>", 1)
        plist.write_text(text)

print("Platform microphone declarations configured.")
