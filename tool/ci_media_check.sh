#!/usr/bin/env bash
# Runs on the emulator: starts the media test, then checks that Android shows
# a media session and an ongoing notification for the app while it plays.
set -u
mkdir -p media-check
flutter test integration_test/media_notification_test.dart -d emulator-5554 > media-check/test.log 2>&1 &
TEST_PID=$!
found=0
for i in $(seq 1 90); do
  sleep 5
  if adb shell dumpsys media_session 2>/dev/null | grep -q "org.alasadfoundation.app" && \
     adb shell dumpsys notification --noredact 2>/dev/null | grep -q "pkg=org.alasadfoundation.app"; then
    found=1
    break
  fi
done
sleep 5
adb shell dumpsys media_session > media-check/media_session.txt 2>&1
adb shell dumpsys notification --noredact > media-check/notification.txt 2>&1
adb shell cmd statusbar expand-notifications
sleep 3
adb exec-out screencap -p > media-check/shade.png
adb shell cmd statusbar collapse
adb shell input keyevent 26
sleep 2
adb shell input keyevent 26
sleep 3
adb exec-out screencap -p > media-check/lockscreen.png
wait $TEST_PID
status=$?
tail -40 media-check/test.log
echo "media notification found: $found, test exit: $status"
if [ "$found" != 1 ] || [ "$status" != 0 ]; then
  echo "::error::No media notification seen for org.alasadfoundation.app"
  exit 1
fi
