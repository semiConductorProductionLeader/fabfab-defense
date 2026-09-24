#!/bin/bash
# arm64 디버그 APK를 만든다 (구현사항 17 §4).
# 사용: tools/build_android.sh [device|emulator]
#   device (기본)  → build/android/fabdefense-debug.apk    (Vulkan Mobile 렌더러)
#   emulator       → build/android/fabdefense-emulator.apk (기능 태그 emulator = OpenGL Compatibility,
#                    창 없는 에뮬레이터에서 Vulkan 화면 표시가 실패하므로 확인용)
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
KIND="${1:-device}"
if [ "$KIND" = "emulator" ]; then
	PRESET="Android Emulator"; OUT="build/android/fabdefense-emulator.apk"
else
	PRESET="Android"; OUT="build/android/fabdefense-debug.apk"
fi
mkdir -p build/android
touch build/.gdignore  # 캡처 PNG 등을 Godot가 가져오지 않게
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-debug "$PRESET" "$OUT"
ls -la "$OUT"
