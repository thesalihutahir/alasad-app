#!/usr/bin/env bash
# Runs on the emulator: installs the Admin audio check app and waits for its result line.
set -u
mkdir -p media-check
PKG=org.alasadfoundation.app.admin
adb install -r build/app/outputs/flutter-apk/app-admin-release.apk
adb logcat -c
adb shell am start -n $PKG/org.alasadfoundation.app.AdminActivity
line=""
for i in $(seq 1 36); do
  sleep 5
  line=$(adb logcat -d 2>/dev/null | grep -m1 "AUDIO_SLIM_RESULT" || true)
  [ -n "$line" ] && break
done
adb logcat -d > media-check/audio-slim-logcat.txt 2>&1
echo "$line"
case "$line" in
  *"ok=true"*) echo "audio slimmer works" ;;
  *) echo "::error::Admin audio slimmer check failed: ${line:-no result}"; grep -iE "AudioSlimmer|MediaCodec|flutter|exception" media-check/audio-slim-logcat.txt | tail -40; exit 1 ;;
esac
