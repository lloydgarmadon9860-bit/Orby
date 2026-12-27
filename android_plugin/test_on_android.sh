#!/bin/bash
# Tries the video maker on a connected Android (a phone, a Quest or an emulator), without Godot. Needs adb.
# Usage: android_plugin/test_on_android.sh [folder for the video]
set -e; cd "$(dirname "$0")"; out=${1:-/tmp/orby-android}; mkdir -p "$out/lib"
export ANDROID_HOME=${ANDROID_HOME:-/opt/gd/sdk}; adb=${ADB:-adb}
gradle --no-daemon --console=plain -q assembleDebug
unzip -o -q build/outputs/aar/*-debug.aar classes.jar -d "$out/lib"
kotlin=$(find ~/.gradle/caches -name "kotlin-stdlib-2.1.20.jar" | head -1)
"$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)/d8" --min-api 29 --lib "$ANDROID_HOME/platforms/android-35/android.jar" --output "$out/test.jar" "$out/lib/classes.jar" "$kotlin" 2> /dev/null
$adb push "$out/test.jar" /data/local/tmp/orby.jar
$adb shell "CLASSPATH=/data/local/tmp/orby.jar app_process / orby.video.TestFilm /data/local/tmp/orby.mp4 ${SIZE:-1280 720} ${WAIT:-60}"
$adb pull /data/local/tmp/orby.mp4 "$out/orby.mp4"
echo "Look at $out/orby.mp4: 3 seconds, red on top, blue below, a white bar moves to the right, one tone and no second one."
