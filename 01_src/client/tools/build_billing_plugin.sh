#!/bin/bash
# 안드로이드 결제 플러그인 AAR을 다시 만든다 (구현사항 215 §5).
# 결과: addons/fab_billing/bin/fab_billing.aar (저장소에 넣는다)
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/corretto-17.0.11/Contents/Home}"
(cd android_plugins/billing && ./gradlew :plugin:assembleRelease -q)
mkdir -p addons/fab_billing/bin
cp android_plugins/billing/plugin/build/outputs/aar/plugin-release.aar addons/fab_billing/bin/fab_billing.aar
ls -la addons/fab_billing/bin/fab_billing.aar
