#!/bin/bash
# 안드로이드 구글 로그인 플러그인 AAR을 다시 만든다 (구현사항 187 §2).
# 결과: addons/fab_social_auth/bin/fab_social_auth.aar (저장소에 넣는다)
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/corretto-17.0.11/Contents/Home}"
(cd android_plugins/social_auth && ./gradlew :plugin:assembleRelease -q)
mkdir -p addons/fab_social_auth/bin
cp android_plugins/social_auth/plugin/build/outputs/aar/plugin-release.aar addons/fab_social_auth/bin/fab_social_auth.aar
ls -la addons/fab_social_auth/bin/fab_social_auth.aar
