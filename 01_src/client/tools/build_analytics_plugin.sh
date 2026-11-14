#!/bin/bash
# 안드로이드 파이어베이스 분석 플러그인 AAR을 다시 만든다 (구현사항 337 §2-1).
# 입력: android_plugins/analytics/google-services.json (Firebase 콘솔에서 받은 파일, 저장소에 둔다 — 비밀 아님)
#       또는 첫 인자로 다른 JSON 경로 (시험용)
# 결과: addons/fab_analytics/bin/fab_analytics.aar (저장소에 넣는다)
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/corretto-17.0.11/Contents/Home}"
JSON="${1:-android_plugins/analytics/google-services.json}"
RES=android_plugins/analytics/plugin/src/main/res/values
if [ ! -f "$JSON" ]; then
	echo "google-services.json이 없다: $JSON (Firebase 콘솔 → 프로젝트 설정 → Android 앱 → 받기)" >&2
	exit 1
fi
mkdir -p "$RES"
python3 tools/firebase_config_xml.py "$JSON" com.factoryjam.fabfabdefense > "$RES/firebase_config.xml"
(cd android_plugins/analytics && ./gradlew :plugin:assembleRelease -q)
mkdir -p addons/fab_analytics/bin
cp android_plugins/analytics/plugin/build/outputs/aar/plugin-release.aar addons/fab_analytics/bin/fab_analytics.aar
ls -la addons/fab_analytics/bin/fab_analytics.aar
