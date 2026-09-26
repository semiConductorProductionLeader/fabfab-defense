#!/bin/bash
# 켜진 에뮬레이터(또는 기기)에 APK를 설치해 실행하고, 인자로 준 이름으로 화면을 캡처한다 (구현사항 17 §4).
# 사용: tools/run_android.sh [캡처 폴더] [APK (기본 build/android/fabdefense-emulator.apk)]
set -euo pipefail
cd "$(dirname "$0")/.."
ADB="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
PKG="com.factoryjam.fabfabdefense"
OUT="${1:-build/android/captures}"
APK="${2:-build/android/fabdefense-emulator.apk}"
mkdir -p "$OUT" build
touch build/.gdignore  # 캡처 PNG를 Godot가 가져오지 않게
"$ADB" wait-for-device
"$ADB" install -r "$APK"
"$ADB" shell am force-stop "$PKG"
"$ADB" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 8
"$ADB" exec-out screencap -p > "$OUT/launch.png"
echo "$OUT/launch.png"
