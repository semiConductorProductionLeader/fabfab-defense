#!/bin/bash
# 끝에서 끝 확인 (구현사항 25 §7): 서버를 빈 포트로 켜고 헤드리스 클라이언트 둘로 협동 판을 돌린다.
#  1) 둘 다 N턴 → 해시 비교 있음·desync 없음
#  2) 한쪽이 턴 300에 나감 → 남은 쪽이 동료를 포기로 받고 N턴까지 진행
#  3) drop: 한쪽이 턴 300에 끊고 2초 뒤 돌아옴 → 둘 다 N턴, desync 없음, 포기 없음 (27 §7)
#  4) expire: 한쪽이 턴 300에 끊고 돌아오지 않음 → 재접속 대기(10초) 뒤 포기로 받고 N턴까지
#  5) reward: 둘 다 판 끝까지 → 녹화를 올려 서버가 재생한 보상 = 기기 계산 (37 §8)
#     보상은 청구(기기 결과)로 바로 지급되고, 뒤 재생(224 §4)이 같은 결과를 내야 한다 — e2e는 표본을 모두 뽑는다
#     먼저 청구한 자리는 짝 기다림(pair_wait)이었다가 짝이 같은 청구를 내면 재생 없이 끝난다(paired, 224 §3-4).
#     둘이 거의 같이 청구하면 두 자리 다 표본이 되지만 순서에 달렸으니, 재생은 협동 1 + 혼자 1 = 2줄 이상을 본다
#  6) solo: 혼자 한 클라이언트 — 상자·가짜 결제(같은 영수증 두 번)·광고 → solo_start → 판 끝 → 보상 (37 §8)
# 서버는 헤드리스 Godot으로 녹화를 재생한다 (econ.godot-bin·client-dir). 빨리 도는 e2e라 걸린 시간 검사는 끈다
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
"$JAVA" -jar "$JAR" --spring.profiles.active=dev --server.port="$PORT" --game.reconnect-wait-ms=10000 \
  --spring.datasource.url=jdbc:h2:mem:e2e \
  --econ.godot-bin="$GODOT" --econ.client-dir="$CLIENT_DIR" --econ.data-dir="$CLIENT_DIR/data" \
  --econ.min-turn-ms=0 --econ.audit.solo-sample=1 --econ.audit.coop-sample=1 --econ.audit.poll-ms=500 \
  --game.relay-rate=0 \
  > "$LOG_DIR/server.log" 2>&1 &  # 판을 실제 시간보다 빨리 돌린다: 릴레이 통을 끈다 (287 §2-1)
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
  [ $ra -eq 0 ] && [ $rb -eq 0 ] && grep -a -q "E2E_RESULT OK" "$LOG_DIR/$name-a.log" && grep -a -q "E2E_RESULT OK" "$LOG_DIR/$name-b.log" || return 1
  # 272 §7: 두 클라이언트가 같은 자리 순서 닉네임을 받았다 (판 끝까지 간 쪽만 nick을 적는다)
  local na nb
  na=$(grep -a -o "nick [0-9./]*" "$LOG_DIR/$name-a.log" | tail -1)
  nb=$(grep -a -o "nick [0-9./]*" "$LOG_DIR/$name-b.log" | tail -1)
  if [ -n "$na" ] && [ -n "$nb" ] && [ "$na" != "$nb" ]; then
    echo "[$name] nickname mismatch: $na vs $nb"
    return 1
  fi
  if [ "$name" = play ] && [ -z "$na" ]; then
    echo "[$name] no nickname"
    return 1
  fi
}

run_one() {  # 이름, 인자
  local name=$1 args=$2
  "$GODOT" --headless --path . -s res://tools/e2e_client.gd -- --server="$URL" $args > "$LOG_DIR/$name.log" 2>&1
  local r=$?
  echo "[$name] $(grep -a E2E_RESULT "$LOG_DIR/$name.log")"
  [ $r -eq 0 ] && grep -a -q "E2E_RESULT OK" "$LOG_DIR/$name.log"
}

rc=0
run_pair play "--turns=600" "--turns=600" || rc=1
run_pair leave "--leave-at=300" "--turns=600 --expect-abandon" || rc=1
run_pair drop "--turns=600 --expect-partner-drop" "--turns=600 --drop-at=300 --back-after=2" || rc=1
run_pair expire "--turns=600 --expect-abandon" "--turns=600 --drop-at=300 --no-return" || rc=1
run_pair reward "--to-end" "--to-end" || rc=1
run_one solo "--solo" || rc=1
# 224 §4: 뒤 재생 — reward(보통 한 자리, 위 설명) + solo 한 판이 "replay ok", 되돌림·보류 거절·포기 없음 (최대 90초)
audits=0
for i in $(seq 1 180); do
  audits=$(grep -a -c "replay ok" "$LOG_DIR/server.log")
  [ "$audits" -ge 2 ] && break
  sleep 0.5
done
sleep 5 # 세 번째(두 자리 다 표본일 때) 재생이 도는 중이면 되돌림 여부까지 본다
audits=$(grep -a -c "replay ok" "$LOG_DIR/server.log")
bad=$(grep -a -c -E "reward revoked|held reward rejected|gave up after" "$LOG_DIR/server.log")
echo "[audit] replay ok $audits, bad $bad"
{ [ "$audits" -ge 2 ] && [ "$bad" -eq 0 ]; } || rc=1
[ $rc -eq 0 ] && echo "e2e: OK" || echo "e2e: FAIL (로그: $LOG_DIR)"
exit $rc
