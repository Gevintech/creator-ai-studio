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
if adb shell pidof $PKG >/dev/null; then echo "RUNNING after start"; STARTED=1; else echo "NOT RUNNING after start"; STARTED=0; fi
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
CRASHED=0
grep -q "FATAL EXCEPTION" logcat_full.txt && grep -A3 "FATAL EXCEPTION" logcat_full.txt | grep -q "Process: $PKG" && CRASHED=1
if [ "${STRICT:-0}" = 1 ] && { [ "$STARTED" = 0 ] || [ "$CRASHED" = 1 ]; }; then
  echo "::error::ScoreMate crashed or did not start on the emulator; not sending this build to Google Play."
  exit 1
fi
exit 0
