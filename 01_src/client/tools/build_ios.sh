#!/bin/bash
# 아이폰 디버그 IPA를 만든다 (구현사항 17 §4-1). 팀 DSA4DYT4R4, 번들 ID는 안드로이드 패키지와 같다.
# 사용: [SERVER_URL=ws://192.168.x.x:8080/ws] tools/build_ios.sh
#   SERVER_URL이 있으면 그 서버에 붙는 빌드 (dev_server.txt에 잠깐 써서 넣고 지운다, 구현사항 25 §6)
#   없으면 운영 서버 (project.godot server_url.template). SERVER_URL=offline 이면 서버 없이 (가짜 매칭)
#   설치: xcrun devicectl device install app --device <기기> build/ios/fabdefense.ipa
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="build/ios/fabdefense.ipa"
mkdir -p build/ios
touch build/.gdignore  # 캡처 PNG 등을 Godot가 가져오지 않게
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
# 에디터용 dev_server.txt(127.0.0.1 등)는 치워 두었다가 끝나면 되돌린다
held=""
if [ -f dev_server.txt ]; then
	held=$(mktemp)
	mv dev_server.txt "$held"
fi
trap 'rm -f dev_server.txt; if [ -n "$held" ]; then mv "$held" dev_server.txt; fi' EXIT
if [ -n "${SERVER_URL:-}" ]; then
	printf '%s\n' "$SERVER_URL" > dev_server.txt
	echo "서버 주소: $SERVER_URL"
fi
tools/write_build_info.sh
"$GODOT" --headless --path . --export-debug "iOS" "$OUT"
ls -la "$OUT"
