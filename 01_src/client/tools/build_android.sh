#!/bin/bash
# arm64 디버그 APK를 만든다 (구현사항 17 §4).
# 사용: [SERVER_URL=ws://192.168.x.x:8080/ws] tools/build_android.sh [device|emulator]
#   SERVER_URL이 있으면 그 서버에 붙는 APK (dev_server.txt에 잠깐 써서 넣고 지운다, 구현사항 25 §6)
#   없으면 운영 서버 (project.godot server_url.template). SERVER_URL=offline 이면 서버 없이 (가짜 매칭)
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
rm -f dev_server.txt
if [ -n "${SERVER_URL:-}" ]; then
	trap 'rm -f dev_server.txt' EXIT
	printf '%s\n' "$SERVER_URL" > dev_server.txt
	echo "서버 주소: $SERVER_URL"
fi
# Gradle 빌드 프리셋(Android)은 res://android/ 빌드 템플릿이 있어야 한다 (새 체크아웃이면 설치, build_release.sh와 같게)
INSTALL=()
[ -d android/build ] || INSTALL=(--install-android-build-template)
tools/write_build_info.sh
"$GODOT" --headless --path . ${INSTALL[@]+"${INSTALL[@]}"} --export-debug "$PRESET" "$OUT"
ls -la "$OUT"
