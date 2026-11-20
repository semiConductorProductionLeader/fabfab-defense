#!/bin/bash
# 안드로이드 로컬 알림 플러그인 AAR을 다시 만든다 (구현사항 343 §5-1).
# 결과: addons/fab_notify/bin/fab_notify.aar (저장소에 넣는다)
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/corretto-17.0.11/Contents/Home}"
(cd android_plugins/notify && ./gradlew :plugin:assembleRelease -q)
mkdir -p addons/fab_notify/bin
cp android_plugins/notify/plugin/build/outputs/aar/plugin-release.aar addons/fab_notify/bin/fab_notify.aar
ls -la addons/fab_notify/bin/fab_notify.aar
