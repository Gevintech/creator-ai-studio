#!/usr/bin/env python3
"""Prepares the generated Android project for Google Play.

Run from the scoreline/ folder after `flutter create --platforms android .`:
  - sets the app name shown on the phone to "ScoreLine"
  - adds the AdMob application id
  - sets the Play Store application id
  - adds the INTERNET permission to release builds
  - signs release builds with android/key.properties when it exists
"""
import pathlib
import re
import sys

APP_LABEL = "ScoreLine"
# Google's test AdMob app id. Replace with your own (ca-app-pub-...~...) before earning.
ADMOB_APP_ID = "ca-app-pub-3940256099942544~3347511713"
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
for perm in ["android.permission.POST_NOTIFICATIONS", "android.permission.RECEIVE_BOOT_COMPLETED", "android.permission.VIBRATE"]:
    if perm not in manifest:
        manifest = re.sub(r"(<manifest[^>]*>)", rf'\1\n    <uses-permission android:name="{perm}"/>', manifest, count=1)
if "ScheduledNotificationReceiver" not in manifest:
    receivers = (
        '\n        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver" />'
        '\n        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />'
        '\n        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">'
        '\n            <intent-filter>'
        '\n                <action android:name="android.intent.action.BOOT_COMPLETED"/>'
        '\n                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>'
        '\n                <action android:name="android.intent.action.QUICKBOOT_POWERON" />'
        '\n                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>'
        '\n            </intent-filter>'
        '\n        </receiver>'
    )
    manifest = manifest.replace("</application>", receivers + "\n    </application>", 1)
if "com.google.android.gms.ads.APPLICATION_ID" not in manifest:
    manifest = manifest.replace(
        "</application>",
        f'    <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="{ADMOB_APP_ID}"/>\n    </application>',
        1,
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
LINT_MARKER = "scoreline: skip lintVital"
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
