#!/usr/bin/env python3
"""Prepares the generated Android project for Google Play.

Run from the scoreline/ folder after `flutter create --platforms android .`:
  - sets the app name shown on the phone to "ScoreMate"
  - adds notification permission, the status-bar icon and the default alert channel
  - adds the AdMob application id
  - sets the Play Store application id
  - adds the INTERNET permission to release builds
  - signs release builds with android/key.properties when it exists
"""
import pathlib
import re
import sys

APP_LABEL = "ScoreMate"
# ScoreMate's AdMob app id.
ADMOB_APP_ID = "ca-app-pub-2384663235959498~8921617401"
APPLICATION_ID = "com.creatorai.pro"

root = pathlib.Path(__file__).resolve().parent.parent
android = root / "android"
if not android.exists():
    sys.exit("android/ folder not found - run `flutter create --platforms android .` first")

# ---------- AndroidManifest.xml ----------
manifest_path = android / "app" / "src" / "main" / "AndroidManifest.xml"
manifest = manifest_path.read_text()
manifest = re.sub(r'android:label="[^"]*"', f'android:label="{APP_LABEL}"', manifest, count=1)
if "android.permission.INTERNET" not in manifest:
    manifest = re.sub(
        r"(<manifest[^>]*>)",
        r'\1\n    <uses-permission android:name="android.permission.INTERNET"/>',
        manifest,
        count=1,
    )
if "com.google.android.gms.ads.APPLICATION_ID" not in manifest:
    manifest = manifest.replace(
        "</application>",
        f'    <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="{ADMOB_APP_ID}"/>\n    </application>',
        1,
    )
if "android.permission.POST_NOTIFICATIONS" not in manifest:
    manifest = re.sub(
        r"(<manifest[^>]*>)",
        r'\1\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>',
        manifest,
        count=1,
    )
# Match alerts from Firebase Cloud Messaging: small monochrome icon, lime accent and
# the channel the notifier worker targets.
if "default_notification_channel_id" not in manifest:
    manifest = manifest.replace(
        "</application>",
        '    <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="live_scores"/>\n'
        '        <meta-data android:name="com.google.firebase.messaging.default_notification_icon" android:resource="@drawable/ic_stat_scoremate"/>\n'
        '        <meta-data android:name="com.google.firebase.messaging.default_notification_color" android:resource="@color/scoremate_accent"/>\n'
        "    </application>",
        1,
    )
res = android / "app" / "src" / "main" / "res"
(res / "drawable").mkdir(parents=True, exist_ok=True)
(res / "values").mkdir(parents=True, exist_ok=True)
(res / "raw").mkdir(parents=True, exist_ok=True)
# A football: white disc with a pentagon cut out (status-bar icons must be one colour).
(res / "drawable" / "ic_stat_scoremate.xml").write_text(
    '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" '
    'android:viewportWidth="24" android:viewportHeight="24">\n'
    '  <path android:fillColor="#FFFFFFFF" android:fillType="evenOdd" '
    'android:pathData="M12,2A10,10 0,1 1,11.99 2Z M12,7.2L16.2,10.25L14.6,15.2L9.4,15.2L7.8,10.25Z"/>\n'
    '  <path android:fillColor="#FFFFFFFF" android:pathData="M11.3,2.6h1.4v4.4h-1.4z M2.9,9.4l0.4,-1.3l4.2,1.4l-0.4,1.3z M20.7,8.1l0.4,1.3l-4.2,1.4l-0.4,-1.3z"/>\n'
    "</vector>\n"
)
(res / "values" / "scoremate_colors.xml").write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="scoremate_accent">#C6FF3D</color>\n</resources>\n'
)
# Keep the icon in release builds (the app also refers to it by name at run time).
(res / "raw" / "keep_scoremate.xml").write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources xmlns:tools="http://schemas.android.com/tools" '
    'tools:keep="@drawable/ic_stat_scoremate,@color/scoremate_accent"/>\n'
)
# Lets url_launcher open the email app (Contact support) on Android 11+.
if 'android.intent.action.SENDTO' not in manifest:
    q = ('\n        <intent>\n            <action android:name="android.intent.action.SENDTO"/>\n            <data android:scheme="mailto"/>\n        </intent>'
         '\n        <intent>\n            <action android:name="android.intent.action.VIEW"/>\n            <data android:scheme="https"/>\n        </intent>')
    if '<queries>' in manifest:
        manifest = manifest.replace('<queries>', '<queries>' + q, 1)
    else:
        manifest = manifest.replace('</manifest>', '    <queries>' + q + '\n    </queries>\n</manifest>', 1)
manifest_path.write_text(manifest)
print("Manifest patched")

# ---------- R8 keep rules ----------
# WorkManager (pulled in by Google Mobile Ads and Firebase) creates its Room database
# by reflection. Without these rules R8 removes WorkDatabase_Impl and the app crashes
# at launch: "Failed to create an instance of androidx.work.impl.WorkDatabase".
# Flutter's Gradle plugin adds android/app/proguard-rules.pro to release builds.
(android / "app" / "proguard-rules.pro").write_text(
    "-keep class * extends androidx.room.RoomDatabase { *; }\n"
    "-keep class androidx.work.impl.WorkDatabase_Impl { *; }\n"
    "-keep class androidx.work.** { *; }\n"
    "-keep class androidx.room.** { *; }\n"
    "-keep class androidx.startup.** { *; }\n"
    "-dontwarn androidx.work.**\n"
    "-dontwarn androidx.room.**\n"
)
print("proguard-rules.pro written")

# google_mobile_ads 9 needs Android 7.0 (API 24) or newer.
MIN_SDK = 24
# ---------- app/build.gradle(.kts) ----------
kts = android / "app" / "build.gradle.kts"
groovy = android / "app" / "build.gradle"

if kts.exists():
    g = kts.read_text()
    g = re.sub(r'applicationId\s*=\s*"[^"]*"', f'applicationId = "{APPLICATION_ID}"', g)
    g = re.sub(r'minSdk\s*=\s*[^\n]+', f'minSdk = maxOf(flutter.minSdkVersion, {MIN_SDK})', g)
    if "keystoreProperties" not in g:
        g = "import java.io.FileInputStream\nimport java.util.Properties\n\n" + g
        g = g.replace(
            "android {",
            'val keystoreProperties = Properties()\n'
            'val keystorePropertiesFile = rootProject.file("key.properties")\n'
            "if (keystorePropertiesFile.exists()) {\n"
            "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
            "}\n\n"
            "android {",
            1,
        )
        g = g.replace(
            "    buildTypes {",
            "    signingConfigs {\n"
            '        create("release") {\n'
            "            if (keystorePropertiesFile.exists()) {\n"
            '                keyAlias = keystoreProperties["keyAlias"] as String\n'
            '                keyPassword = keystoreProperties["keyPassword"] as String\n'
            '                storeFile = file(keystoreProperties["storeFile"] as String)\n'
            '                storePassword = keystoreProperties["storePassword"] as String\n'
            "            }\n"
            "        }\n"
            "    }\n\n"
            "    buildTypes {",
            1,
        )
        g = g.replace(
            'signingConfig = signingConfigs.getByName("debug")',
            'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") '
            'else signingConfigs.getByName("debug")',
        )
    if "isCoreLibraryDesugaringEnabled" not in g:
        g = re.sub(r"compileOptions\s*\{", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", g, count=1)
        g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    kts.write_text(g)
    print("build.gradle.kts patched")
elif groovy.exists():
    g = groovy.read_text()
    g = re.sub(r'applicationId\s*=?\s*"[^"]*"', f'applicationId = "{APPLICATION_ID}"', g)
    g = re.sub(r'minSdk(Version)?\s*=?\s*[^\n]+', f'minSdkVersion Math.max(flutter.minSdkVersion, {MIN_SDK})', g)
    if "keystoreProperties" not in g:
        g = g.replace(
            "android {",
            "def keystoreProperties = new Properties()\n"
            "def keystorePropertiesFile = rootProject.file('key.properties')\n"
            "if (keystorePropertiesFile.exists()) {\n"
            "    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n"
            "}\n\n"
            "android {",
            1,
        )
        g = g.replace(
            "    buildTypes {",
            "    signingConfigs {\n"
            "        release {\n"
            "            if (keystorePropertiesFile.exists()) {\n"
            "                keyAlias keystoreProperties['keyAlias']\n"
            "                keyPassword keystoreProperties['keyPassword']\n"
            "                storeFile file(keystoreProperties['storeFile'])\n"
            "                storePassword keystoreProperties['storePassword']\n"
            "            }\n"
            "        }\n"
            "    }\n\n"
            "    buildTypes {",
            1,
        )
        g = re.sub(
            r"signingConfig\s*=?\s*signingConfigs\.debug",
            "signingConfig keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug",
            g,
        )
    if "coreLibraryDesugaringEnabled" not in g:
        g = re.sub(r"compileOptions\s*\{", "compileOptions {\n        coreLibraryDesugaringEnabled true", g, count=1)
        g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    groovy.write_text(g)
    print("build.gradle patched")
else:
    sys.exit("No app build.gradle found")

# ---------- root build.gradle(.kts) ----------
# Release builds run Android "lintVital" checks on every plugin. On current
# Flutter/AGP this checker can crash inside third-party plugin sources
# (e.g. firebase_core in the earlier app), failing the release even though the app compiles.
# The app's own code is checked by `flutter analyze` and tests in CI.
LINT_MARKER = "scoremate: skip lintVital"
LINT_BLOCK = (
    f"\n// {LINT_MARKER}\n"
    "allprojects {\n"
    "    tasks.matching { it.name.startsWith(\"lintVital\") }.configureEach { enabled = false }\n"
    "}\n"
)
for name in ("build.gradle.kts", "build.gradle"):
    root_gradle = android / name
    if root_gradle.exists():
        text = root_gradle.read_text()
        if LINT_MARKER not in text:
            root_gradle.write_text(text + LINT_BLOCK)
        print(f"{name} (root) patched: lintVital disabled")
        break
