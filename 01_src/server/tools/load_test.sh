#!/bin/bash
# 서버 부하 테스트 (구현사항 207 §5)
#   tools/load_test.sh relay  [--pairs 50,100,200] [--turns 600] [--ramp 100] [--url ws://…/ws] [--version p7-…] [--out report.json]
#   tools/load_test.sh verify [--threads 1,2,4] [--count N] [--match-minutes 20] [--out report.json]
# relay: --url이 없으면 서버를 빈 포트·메모리 DB로 따로 띄우고(개발자가 켠 8080 서버는 건드리지 않는다) 끝나면 끈다.
#        1초마다 서버 CPU·RSS를 적어 단계별로 붙인다. --url이면 그 서버에 봇 계정이 판 수 × 2개 생기고,
#        --version이 없으면 이 작업 트리의 판 버전(data_version.sh)으로 붙는다 (운영 설정 서버의 289 §1-2 검사).
# verify: 봇이 끝까지 둔 녹화를 만들고 서버와 같은 검증기(헤드리스 Godot)를 동시 수별로 돌린다.
set -uo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.."
SERVER_DIR=$(pwd)
CLIENT_DIR=$(cd "$SERVER_DIR/../client" && pwd)
OUT_DIR="$SERVER_DIR/build/load"
mkdir -p "$OUT_DIR"

MODE="${1:-}"
[ $# -gt 0 ] && shift
case "$MODE" in
  relay|verify) ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac

has_arg() {  # 인자 목록에 --이름이 있나
  local want=$1; shift
  for a in "$@"; do [ "$a" = "$want" ] && return 0; done
  return 1
}

run_bots() {
  ./gradlew -q loadTest -Pargs="$*"
}

if [ "$MODE" = "verify" ]; then
  "$GODOT" --headless --path "$CLIENT_DIR" --import >/dev/null 2>&1
  REC="$OUT_DIR/load_recording.json"
  "$GODOT" --headless --path "$CLIENT_DIR" -s res://tools/make_load_recording.gd -- "$REC" | grep LOAD_RECORDING \
    || { echo "녹화를 만들지 못했다"; exit 1; }
  run_bots verify --recording "$REC" --godot "$GODOT" --client-dir "$CLIENT_DIR" "$@"
  exit $?
fi

if has_arg --url "$@"; then
  echo "주의: --url 서버의 DB에 봇 계정이 (판 수 × 2)개씩 생긴다. 운영 서버에는 쓰지 않는다."
  # 운영 설정(prod) 서버는 모르는 판 버전의 판 시작을 UPDATE_REQUIRED로 거절한다 (289 §1-2) → 이 작업 트리의 진짜 판 버전으로
  if has_arg --version "$@"; then run_bots relay "$@"; else run_bots relay --version "$(tools/data_version.sh)" "$@"; fi
  exit $?
fi

./gradlew -q bootJar || { echo "server build failed"; exit 1; }
# 서버는 Java 25 (25 §2): e2e_coop.sh와 같은 방법으로 찾는다
if [ -n "${JAVA_HOME:-}" ]; then JAVA="$JAVA_HOME/bin/java"
elif J=$(/usr/libexec/java_home -v 25 2>/dev/null); then JAVA="$J/bin/java"
else JAVA=java; fi
JAR=$(ls "$SERVER_DIR"/build/libs/*.jar | grep -v plain | head -1)
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
ENV_FILE=build/no-such.env "$JAVA" -jar "$JAR" --spring.profiles.active=dev --server.port="$PORT" \
  --spring.datasource.url=jdbc:h2:mem:load --logging.level.com.fabdefense=WARN \
  --game.max-connections-per-ip=0 --game.max-connections=0 --game.register-per-ip-hour=0 \
  > "$OUT_DIR/server.log" 2>&1 &  # 한 기계에서 봇 수천 개: IP당 연결·등록 제한을 끈다 (287 §7)
SPID=$!
STATS="$OUT_DIR/server_stats.txt"
: > "$STATS"
(
  while kill -0 "$SPID" 2>/dev/null; do
    echo "$(python3 -c 'import time; print(int(time.time() * 1000))') $(ps -o %cpu=,rss= -p "$SPID")" >> "$STATS"
    sleep 1
  done
) &
SAMPLER=$!
trap 'kill $SPID $SAMPLER 2>/dev/null' EXIT
for i in $(seq 1 60); do
  curl -s -o /dev/null "http://127.0.0.1:$PORT/ws" && break
  sleep 0.5
done
echo "서버: 포트 $PORT (로그 $OUT_DIR/server.log)"
run_bots relay --url "ws://127.0.0.1:$PORT/ws" --server-stats "$STATS" "$@"
