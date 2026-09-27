#!/bin/bash
# 연결된 아이폰에 지금 코드를 빌드해 설치하고 실행한다 (build_ios.sh + devicectl).
# 사용: tools/run_ios.sh [기기 이름 일부 (기본 iPhone)]
#   SERVER_URL을 주지 않으면 이 맥의 LAN IP로 ws://<ip>:8080/ws 를 넣는다.
#   NO_SERVER=1 이면 서버 주소 없이 빌드한다 (가짜 매칭).
set -euo pipefail
cd "$(dirname "$0")/.."
PKG="com.factoryjam.fabfabdefense"
MATCH="${1:-iPhone}"

DEVICE=$(xcrun devicectl list devices 2>/dev/null \
	| grep -i "$MATCH" | grep "available" | grep -v "unavailable" | grep -oE '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' | head -1 || true)
if [ -z "$DEVICE" ]; then
	echo "연결된 '$MATCH' 기기를 못 찾았다. USB 연결·잠금 해제·신뢰를 확인할 것." >&2
	xcrun devicectl list devices >&2 || true
	exit 1
fi
echo "기기: $DEVICE"

if [ -z "${NO_SERVER:-}" ] && [ -z "${SERVER_URL:-}" ]; then
	IP=$(ipconfig getifaddr en0 || ipconfig getifaddr en1 || true)
	if [ -n "$IP" ]; then
		export SERVER_URL="ws://$IP:8080/ws"
	fi
fi
if [ -n "${SERVER_URL:-}" ] && ! lsof -iTCP:8080 -sTCP:LISTEN >/dev/null 2>&1; then
	echo "주의: 8080에 서버가 안 떠 있다. 온라인 기능을 보려면 서버를 켤 것 (cd 01_src/server && ./gradlew bootRun)." >&2
fi

tools/build_ios.sh
xcrun devicectl device install app --device "$DEVICE" build/ios/fabdefense.ipa
xcrun devicectl device process launch --device "$DEVICE" "$PKG" \
	|| echo "실행 실패 — 폰 잠금을 풀고 앱을 직접 열 것 (설치는 끝남)." >&2
