#!/usr/bin/env bash
# Runs on the emulator: installs the media test app (built in release mode),
# starts it, and checks that Android shows a media session and an ongoing
# notification for the app while it plays.
set -u
mkdir -p media-check
PKG=org.alasadfoundation.app
adb install -r build/app/outputs/flutter-apk/app-public-release.apk
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS || true
adb logcat -c
adb shell am start -n $PKG/com.ryanheise.audioservice.AudioServiceActivity
found=0
for i in $(seq 1 36); do
  sleep 5
  if adb shell dumpsys media_session 2>/dev/null | grep -q "$PKG" && \
     adb shell dumpsys notification --noredact 2>/dev/null | grep -q "pkg=$PKG"; then
    found=1
    break
  fi
done
sleep 3
adb shell dumpsys media_session > media-check/media_session.txt 2>&1
adb shell dumpsys notification --noredact > media-check/notification.txt 2>&1
adb logcat -d > media-check/logcat.txt 2>&1
adb shell cmd statusbar expand-notifications
sleep 3
adb exec-out screencap -p > media-check/shade.png
adb shell cmd statusbar collapse
adb shell input keyevent 26
sleep 2
adb shell input keyevent 26
sleep 3
adb exec-out screencap -p > media-check/lockscreen.png
grep -iE "flutter|audio_service|AudioService|exception" media-check/logcat.txt | tail -40
echo "media notification found: $found"
if [ "$found" != 1 ]; then
  echo "::error::No media notification seen for $PKG"
  exit 1
fi
