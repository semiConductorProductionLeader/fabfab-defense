#!/bin/bash
# 개발자 기기의 Godot 편집기 설정에 Android SDK·JDK 경로를 채운다 (구현사항 17 §4). 저장소 밖 파일만 바꾼다.
set -euo pipefail
SETTINGS="$HOME/Library/Application Support/Godot/editor_settings-4.7.tres"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
JDK="$(/usr/libexec/java_home -v 17)"
TPL="$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable/android_debug.apk"
[ -f "$SETTINGS" ] || { echo "편집기 설정 파일이 없다: 에디터를 한 번 켜서 만든다" >&2; exit 1; }
[ -f "$TPL" ] || { echo "내보내기 템플릿이 없다: $TPL" >&2; exit 1; }
set_key() {
	local key="$1" val="$2"
	if grep -q "^$key = " "$SETTINGS"; then
		/usr/bin/sed -i '' "s#^$key = .*#$key = \"$val\"#" "$SETTINGS"
	else
		echo "$key = \"$val\"" >> "$SETTINGS"
	fi
}
set_key "export/android/android_sdk_path" "$SDK"
set_key "export/android/java_sdk_path" "$JDK"
grep "^export/android/" "$SETTINGS"
