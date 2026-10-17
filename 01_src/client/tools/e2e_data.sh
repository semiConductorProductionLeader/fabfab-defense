#!/bin/bash
# 데이터 핫 업데이트 끝에서 끝 (구현사항 329 §6): 시작 코인만 바꾼 데이터 사본으로 서버를 켜고 (판 버전 검사 켬)
# 헤드리스 클라이언트가 받아 바꾸는지(fetch), 다시 켜면 저장한 데이터로 시작하는지(restart) 본다 (tools/e2e_data.gd).
# 서버 DB는 메모리 — 장부에는 이 노드 데이터만 있어 앱 데이터 판은 UPDATE_REQUIRED가 된다 (바꾸기 전 확인)
set -uo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.."
CLIENT_DIR=$(pwd)
SERVER_DIR="$CLIENT_DIR/../server"
LOG_DIR="$CLIENT_DIR/build/e2e_data"
mkdir -p "$LOG_DIR"
touch "$CLIENT_DIR/build/.gdignore"
DATA=$(mktemp -d)
SPID=
trap '[ -n "$SPID" ] && kill $SPID 2>/dev/null; rm -rf "$DATA"' EXIT
cp data/*.json "$DATA/"
# 시작 코인 + 15 (지금 값이 무엇이든 — 조정 배포가 이 확인을 깨지 않게)
perl -pi -e 's/"start_coins": *([0-9]+)/"start_coins": @{[$1 + 15]}/' "$DATA/rules.json"
cmp -s data/rules.json "$DATA/rules.json" && { echo "rules.json has no start_coins"; exit 1; }

(cd "$SERVER_DIR" && ./gradlew -q bootJar) || { echo "server build failed"; exit 1; }
if [ -n "${JAVA_HOME:-}" ]; then JAVA="$JAVA_HOME/bin/java"
elif J=$(/usr/libexec/java_home -v 25 2>/dev/null); then JAVA="$J/bin/java"
else JAVA=java; fi
JAR=$(ls "$SERVER_DIR"/build/libs/*.jar | grep -v plain | head -1)
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
"$JAVA" -jar "$JAR" --spring.profiles.active=dev --server.port="$PORT" \
  --spring.datasource.url=jdbc:h2:mem:e2edata \
  --econ.godot-bin="$GODOT" --econ.client-dir="$CLIENT_DIR" --econ.data-dir="$DATA" \
  --econ.integrity.check-versions=true \
  > "$LOG_DIR/server.log" 2>&1 &
SPID=$!
for i in $(seq 1 60); do
  curl -s -o /dev/null "http://127.0.0.1:$PORT/ws" && break
  sleep 0.5
done
URL="ws://127.0.0.1:$PORT/ws"
"$GODOT" --headless --path . --import >/dev/null 2>&1

rc=0
for phase in fetch restart; do
  "$GODOT" --headless --path . -s res://tools/e2e_data.gd -- --server="$URL" --data="$DATA" --phase=$phase \
    > "$LOG_DIR/$phase.log" 2>&1
  r=$?
  echo "[$phase] $(grep -a E2E_RESULT "$LOG_DIR/$phase.log")"
  # Godot은 스크립트 파싱에 실패해도 0으로 끝난다: 결과 줄이 OK여야 성공
  { [ $r -eq 0 ] && grep -a -q "E2E_RESULT OK" "$LOG_DIR/$phase.log"; } || rc=1
done
[ $rc -eq 0 ] && echo "e2e data: OK" || echo "e2e data: FAIL (로그: $LOG_DIR)"
exit $rc
