#!/bin/bash
# 빌드 식별자 파일 build_info.txt를 쓴다 (구현사항 262 §6-3 바뀜 1): "<git 짧은 커밋> <UTC 시각>".
# 내보낸 앱에 들어가 오류 보고의 dist가 된다 — 같은 1.0.0이라도 어느 빌드에서 난 오류인지 알 수 있게.
# 빌드 스크립트가 내보내기 직전에 부른다. 작업 트리에 커밋 안 된 변경이 있으면 커밋 뒤에 "+"를 붙인다. gitignore.
set -euo pipefail
cd "$(dirname "$0")/.."
sha="$(git rev-parse --short=7 HEAD 2>/dev/null || echo unknown)"
if [ "$sha" != unknown ] && ! git diff --quiet HEAD -- . 2>/dev/null; then sha="$sha+"; fi
printf '%s %s\n' "$sha" "$(date -u +%Y%m%dT%H%MZ)" > build_info.txt
echo "빌드 식별자: $(cat build_info.txt)"
