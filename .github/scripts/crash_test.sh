#!/bin/bash
# Used by .github/workflows/crash-test.yml inside the emulator.
set -x
PKG=com.creatorai.pro
adb install -r app-release.apk
adb logcat -c
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1
sleep 40
adb logcat -d > logcat_start.txt
adb shell pidof $PKG && echo "RUNNING after start" || echo "NOT RUNNING after start"
# Tap around the screens.
adb shell monkey -p $PKG --pct-syskeys 0 --pct-appswitch 5 --throttle 400 -s 42 300 || true
sleep 10
adb shell input keyevent KEYCODE_HOME
sleep 40
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1
sleep 20
adb shell pidof $PKG && echo "RUNNING at end" || echo "NOT RUNNING at end"
adb logcat -d > logcat_full.txt
echo "===== CRASHES ====="
grep -n -A40 -E "FATAL EXCEPTION|Fatal signal|ANR in|E/flutter|beginning of crash" logcat_full.txt | head -300 || true
echo "===== APP LOG ====="
grep -E "flutter|AndroidRuntime|Ads|DEBUG  " logcat_full.txt | head -150 || true
exit 0
