#!/bin/bash
# 안드로이드 스토어 평가 플러그인 AAR을 다시 만든다 (구현사항 313 §5).
# 결과: addons/fab_review/bin/fab_review.aar (저장소에 넣는다)
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/corretto-17.0.11/Contents/Home}"
(cd android_plugins/review && ./gradlew :plugin:assembleRelease -q)
mkdir -p addons/fab_review/bin
cp android_plugins/review/plugin/build/outputs/aar/plugin-release.aar addons/fab_review/bin/fab_review.aar
ls -la addons/fab_review/bin/fab_review.aar
