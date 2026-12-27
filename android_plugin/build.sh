#!/bin/bash
# Builds addons/orby/android/orby-video.aar. Needs JDK 17 or newer, Gradle 8 and the Android SDK (ANDROID_HOME).
set -e; cd "$(dirname "$0")"
export ANDROID_HOME=${ANDROID_HOME:-/opt/gd/sdk}
gradle --no-daemon --console=plain assembleRelease
cp build/outputs/aar/*-release.aar ../addons/orby/android/orby-video.aar
ls -l ../addons/orby/android/orby-video.aar
