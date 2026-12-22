#!/usr/bin/env bash
# Runs on the emulator: installs the Admin audio check app and waits for its result line.
set -u
mkdir -p media-check
PKG=org.alasadfoundation.app.admin
adb install -r build/app/outputs/flutter-apk/app-admin-release.apk
# The video check reads a clip from the app's own external folder (made by ffmpeg in CI).
if [ -f media-check-src/src.mp4 ]; then
  adb shell mkdir -p /sdcard/Android/data/$PKG/files
  adb push media-check-src/src.mp4 /sdcard/Android/data/$PKG/files/src.mp4
fi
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

# Video slimmer: wait for its result, and check the progress notification's service runs meanwhile.
vline=""
service="no"
for i in $(seq 1 60); do
  sleep 5
  if [ "$service" = "no" ] && adb shell dumpsys activity services $PKG 2>/dev/null | grep -q "VideoWorkService"; then service="yes"; fi
  vline=$(adb logcat -d 2>/dev/null | grep -m1 "VIDEO_SLIM_RESULT" || true)
  [ -n "$vline" ] && break
done
adb logcat -d > media-check/video-slim-logcat.txt 2>&1
echo "$vline foregroundService=$service"
echo "$vline foregroundService=$service" > media-check/video-slim-result.txt
# Admin alerts: report whether the Admin app gets a push token (informational).
for i in $(seq 1 18); do
  pline=$(adb logcat -d 2>/dev/null | grep -m1 "ADMIN_PUSH_RESULT" || true)
  [ -n "$pline" ] && break
  sleep 5
done
echo "${pline:-ADMIN_PUSH_RESULT none}" | tee media-check/admin-push-result.txt
# Our video player plays the converted file (video_player on the Admin build's media3 1.11.2).
yline=$(adb logcat -d 2>/dev/null | grep -m1 "VIDEO_PLAY_RESULT" || true)
echo "${yline:-VIDEO_PLAY_RESULT none}" | tee media-check/video-play-result.txt
case "$yline" in
  *"ok=true"*) echo "video player works" ;;
  *) echo "::error::Admin video player check failed: ${yline:-no result}"; adb logcat -d | grep -iE "ExoPlayer|media3|VideoPlayer|PlaybackException" | tail -40; exit 1 ;;
esac
case "$vline" in
  *"ok=true"*) [ "$service" = "yes" ] && echo "video slimmer works" || { echo "::error::Video slimmer ran but its foreground service was not seen"; exit 1; } ;;
  *) echo "::error::Admin video slimmer check failed: ${vline:-no result}"; grep -iE "VideoSlimmer|Transformer|ExportException|MediaCodec|flutter|exception" media-check/video-slim-logcat.txt | tail -60; exit 1 ;;
esac
