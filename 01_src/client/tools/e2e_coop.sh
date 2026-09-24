#!/bin/bash
# 끝에서 끝 확인 (구현사항 25 §7): 서버를 빈 포트로 켜고 헤드리스 클라이언트 둘로 협동 판을 돌린다.
#  1) 둘 다 N턴 → 해시 비교 있음·desync 없음
#  2) 한쪽이 턴 300에 나감 → 남은 쪽이 동료를 포기로 받고 N턴까지 진행
#  3) drop: 한쪽이 턴 300에 끊고 2초 뒤 돌아옴 → 둘 다 N턴, desync 없음, 포기 없음 (27 §7)
#  4) expire: 한쪽이 턴 300에 끊고 돌아오지 않음 → 재접속 대기(10초) 뒤 포기로 받고 N턴까지
# 클라이언트는 매칭 때 게스트 계정을 등록한다(메모리). 서버 DB도 메모리 (29 §6)
set -uo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.."
CLIENT_DIR=$(pwd)
SERVER_DIR="$CLIENT_DIR/../server"
LOG_DIR="$CLIENT_DIR/build/e2e"
mkdir -p "$LOG_DIR"
touch "$CLIENT_DIR/build/.gdignore"

(cd "$SERVER_DIR" && ./gradlew -q bootJar) || { echo "server build failed"; exit 1; }
# 서버는 Java 25 (25 §2): JAVA_HOME이 있으면 그것, 없으면 macOS java_home으로 25를 찾고, 그래도 없으면 PATH의 java
if [ -n "${JAVA_HOME:-}" ]; then JAVA="$JAVA_HOME/bin/java"
elif J=$(/usr/libexec/java_home -v 25 2>/dev/null); then JAVA="$J/bin/java"
else JAVA=java; fi
JAR=$(ls "$SERVER_DIR"/build/libs/*.jar | grep -v plain | head -1)
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
"$JAVA" -jar "$JAR" --server.port="$PORT" --game.reconnect-wait-ms=10000 \
  --spring.datasource.url=jdbc:h2:mem:e2e > "$LOG_DIR/server.log" 2>&1 &
SPID=$!
trap 'kill $SPID 2>/dev/null' EXIT
for i in $(seq 1 60); do
  curl -s -o /dev/null "http://127.0.0.1:$PORT/ws" && break
  sleep 0.5
done
URL="ws://127.0.0.1:$PORT/ws"
"$GODOT" --headless --path . --import >/dev/null 2>&1

run_pair() {  # 이름, A 인자, B 인자
  local name=$1 a_args=$2 b_args=$3
  "$GODOT" --headless --path . -s res://tools/e2e_client.gd -- --server="$URL" $a_args > "$LOG_DIR/$name-a.log" 2>&1 &
  local pa=$!
  sleep 0.3
  "$GODOT" --headless --path . -s res://tools/e2e_client.gd -- --server="$URL" $b_args > "$LOG_DIR/$name-b.log" 2>&1 &
  local pb=$!
  wait $pa; local ra=$?
  wait $pb; local rb=$?
  echo "[$name] A: $(grep -a E2E_RESULT "$LOG_DIR/$name-a.log")"
  echo "[$name] B: $(grep -a E2E_RESULT "$LOG_DIR/$name-b.log")"
  # Godot은 스크립트 파싱에 실패해도 0으로 끝난다: 결과 줄이 OK여야 성공
  [ $ra -eq 0 ] && [ $rb -eq 0 ] && grep -a -q "E2E_RESULT OK" "$LOG_DIR/$name-a.log" && grep -a -q "E2E_RESULT OK" "$LOG_DIR/$name-b.log"
}

rc=0
run_pair play "--turns=600" "--turns=600" || rc=1
run_pair leave "--leave-at=300" "--turns=600 --expect-abandon" || rc=1
run_pair drop "--turns=600 --expect-partner-drop" "--turns=600 --drop-at=300 --back-after=2" || rc=1
run_pair expire "--turns=600 --expect-abandon" "--turns=600 --drop-at=300 --no-return" || rc=1
[ $rc -eq 0 ] && echo "e2e: OK" || echo "e2e: FAIL (로그: $LOG_DIR)"
exit $rc
