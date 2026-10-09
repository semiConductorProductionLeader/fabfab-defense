#!/usr/bin/env bash
# 게이트웨이 + 노드 둘 + PostgreSQL을 이 맥의 도커에 띄워 확인한다 (구현사항 248 §12). 끝나면(오류여도) 내리고 볼륨까지 지운다.
# 운영과 같은 gateway/·node/ compose와 rollout.sh를 쓴다 (SSH 대신 LOCAL_ROOT 폴더). 호스트에는 게이트웨이의 빈 포트 하나만 연다.
#  1) 게이트웨이 /healthz ok, /admin/mail·/nope 404, /ws/n/n1·n2 악수 101, /ws/n/zz 404
#  2) 협동 판이 노드를 넘어 모임: e2e 클라이언트 둘 (play, reward — 판 결과가 판 노드로, 보상 = 기기 계산), 서버 로그에 redirect
#  3) 릴레이 봇 5판 (게이트웨이 /ws, 봇도 redirect를 따른다)
#  4) 노드 둘 공유 상태 (317 §7): 같은 계정 동시 쓰기(둘 다 ok, rev +2), n1을 내린 뒤 n1의 판 결과를 n2로(ok·보상·다시 보내면 같은 답),
#     n2에서 계정을 지우면 n1 연결이 sweep 뒤 AUTH_REQUIRED; 협동 판 기록이 match_book에 남음 (DB 조회)
#  5) 드레인: n1 드레인 → /readyz 503, 새 /ws는 n2로만, /ws/n/n1은 그대로 → rollout.sh nodes n1 → 다시 준비
set -uo pipefail
cd "$(dirname "$0")"
DEPLOY_DIR=$(pwd)
SRC_DIR=$(cd .. && pwd)
CLIENT_DIR="$SRC_DIR/client"
GODOT="${GODOT:-$(ls -d /Applications/Godot*.app | head -1)/Contents/MacOS/Godot}"
TAG=$(openssl rand -hex 3)
NET="fabcc-$TAG"
IMAGE="fabcc-server:$TAG"
PG="fabcc-pg-$TAG"
WORK=$(mktemp -d)
GW_PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
BASE="http://127.0.0.1:$GW_PORT"
WS="ws://127.0.0.1:$GW_PORT/ws"
DB_PASSWORD="check-$(openssl rand -hex 8)"
ADMIN_TOKEN="check-$(openssl rand -hex 20)"  # 305 §6: 관리 포트는 32자 이상만
fail=0
check() { if [ "$2" = "$3" ]; then echo "통과: $1"; else echo "실패: $1 (기대 $3, 받음 $2)"; fail=1; fi; }
dc() { local d=$1; shift; (cd "$WORK/$d" && docker compose "$@"); }
cleanup() {
  for d in gateway n1 n2; do [ -d "$WORK/$d" ] && dc "$d" down -v --remove-orphans >/dev/null 2>&1; done
  docker rm -f "$PG" >/dev/null 2>&1
  docker network rm "$NET" >/dev/null 2>&1
  docker image rm "$IMAGE" >/dev/null 2>&1
  rm -rf "$WORK"
}
trap cleanup EXIT

echo "== 이미지 빌드 ($IMAGE)"
docker build -q -f "$DEPLOY_DIR/Dockerfile" -t "$IMAGE" "$SRC_DIR" >/dev/null || { echo "실패: 이미지 빌드"; exit 1; }
docker network create "$NET" >/dev/null
docker run -d --name "$PG" --network "$NET" --network-alias pg -e POSTGRES_DB=fabdefense -e POSTGRES_USER=fab \
  -e POSTGRES_PASSWORD="$DB_PASSWORD" postgres:17-alpine >/dev/null || { echo "실패: PostgreSQL"; exit 1; }
for i in $(seq 1 30); do docker exec "$PG" pg_isready -U fab -d fabdefense >/dev/null 2>&1 && break; sleep 1; done

# e2e 클라이언트는 판을 1ms마다 한 턴으로 돌린다 (실제는 50ms): e2e_coop.sh처럼 판 시간 상한(ECON_MINTURNMS=0)과
# 릴레이 토큰 통(GAME_RELAYRATE=0, 287 §2-1 — 켜 두면 턴 400쯤에서 RATE_LIMITED로 끊긴다)을 끈다. 그 밖 제한은 운영 기본값 그대로
for n in n1 n2; do
  mkdir -p "$WORK/$n"
  cp "$DEPLOY_DIR/cluster-check/node.override.yaml" "$WORK/$n/compose.override.yaml"
  cat > "$WORK/$n/.env" <<EOV
COMPOSE_PROJECT_NAME=fabcc-$TAG-$n
CLUSTER_NET=$NET
NODE_ID=$n
NODE_BIND=127.0.0.1
SERVER_IMAGE=$IMAGE
DB_URL=jdbc:postgresql://pg:5432/fabdefense
DB_USER=fab
DB_PASSWORD=$DB_PASSWORD
ADMIN_TOKEN=$ADMIN_TOKEN
IAP_GOOGLE_TEST_PURCHASES=true
ECON_MINTURNMS=0
GAME_RELAYRATE=0
EOV
done
mkdir -p "$WORK/gateway"
cp "$DEPLOY_DIR/cluster-check/gateway.override.yaml" "$WORK/gateway/compose.override.yaml"
cat > "$WORK/gateway/.env" <<EOV
COMPOSE_PROJECT_NAME=fabcc-$TAG-gw
CLUSTER_NET=$NET
GW_PORT=$GW_PORT
DOMAIN=:80
EOV

export LOCAL_ROOT="$WORK" NODES="n1=n1 n2=n2" GATEWAY_NODES="n1=n1:8080 n2=n2:8080" IMAGE SKIP_PULL=1 \
  CHECK_BASE="$BASE" DRAIN_GRACE=2
# 운영 첫 배포와 같은 차례: 게이트웨이(노드가 아직 없어도 뜬다) → 노드
echo "== rollout.sh gateway"
"$DEPLOY_DIR/rollout.sh" gateway || { echo "실패: 게이트웨이"; exit 1; }
echo "== rollout.sh nodes (처음 띄움)"
"$DEPLOY_DIR/rollout.sh" nodes || { echo "실패: 노드 띄우기"; exit 1; }
for i in $(seq 1 30); do [ "$(curl -s "$BASE/healthz")" = ok ] && break; sleep 1; done

code() { curl -s -o /dev/null -w '%{http_code}' --max-time 3 "$@" || true; }
hs() { code --http1.1 -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
  -H 'Sec-WebSocket-Key: ZmFiZGVmZW5zZS1jaGVjaw==' "$BASE$1"; }
check "게이트웨이 healthz" "$(curl -s "$BASE/healthz")" "ok"
check "/admin/mail 404" "$(code "$BASE/admin/mail")" "404"
check "/admin/drain 404" "$(code -X POST "$BASE/admin/drain")" "404"
check "/nope 404" "$(code "$BASE/nope")" "404"
check "/ws/n/n1 악수" "$(hs /ws/n/n1)" "101"
check "/ws/n/n2 악수" "$(hs /ws/n/n2)" "101"
check "/ws/n/zz 404" "$(hs /ws/n/zz)" "404"
check "/ws/n/n1 welcome.node" "$(python3 cluster-check/ws_probe.py "$WS/n/n1" | tr -d ' ')" "n1"
check "/ws/n/n2 welcome.node" "$(python3 cluster-check/ws_probe.py "$WS/n/n2" | tr -d ' ')" "n2"

echo "== 협동 판 (게이트웨이 /ws)"
[ -d "$CLIENT_DIR/.godot" ] || "$GODOT" --headless --path "$CLIENT_DIR" --import >/dev/null 2>&1
pair() {  # 이름, 인자
  (cd "$CLIENT_DIR" && "$GODOT" --headless --path . -s res://tools/e2e_client.gd -- --server="$WS" $2 > "$WORK/$1-a.log" 2>&1) &
  local pa=$!
  sleep 0.5
  (cd "$CLIENT_DIR" && "$GODOT" --headless --path . -s res://tools/e2e_client.gd -- --server="$WS" $2 > "$WORK/$1-b.log" 2>&1) &
  local pb=$!
  wait $pa; wait $pb
  for s in a b; do
    local line
    line=$(grep -a E2E_RESULT "$WORK/$1-$s.log")
    echo "  [$1 $s] $line"
    [[ "$line" == *"E2E_RESULT OK"* ]] || fail=1
  done
}
pair play "--turns=600"
pair reward "--to-end"
redirects=$( (dc n1 logs server; dc n2 logs server) 2>/dev/null | grep -a -c "redirect to")
echo "  redirect ${redirects}번"
[ "$redirects" -ge 1 ] && echo "통과: 판이 노드를 넘어 모임" || { echo "실패: redirect가 없다 (두 사람이 같은 노드에만 붙었나)"; fail=1; }

echo "== 릴레이 봇 5판"
(cd "$SRC_DIR/server" && tools/load_test.sh relay --pairs 5 --turns 200 --url "$WS") > "$WORK/relay.txt" 2>&1
grep -q "통과" "$WORK/relay.txt" && echo "통과: 릴레이 5판" || { echo "실패: 릴레이"; tail -20 "$WORK/relay.txt"; fail=1; }

echo "== 노드 둘 공유 상태 (317 §7)"
psql() { docker exec "$PG" psql -U fab -d fabdefense -tAc "$1" 2>/dev/null | tr -d ' '; }
check "협동 판 기록이 match_book에 (판 끝 저장)" "$([ "$(psql "SELECT COUNT(*) FROM match_book WHERE NOT solo AND log IS NOT NULL")" -ge 1 ] && echo yes)" "yes"
check "판 결과 줄(match_audits)이 판 머리와 짝" "$([ "$(psql "SELECT COUNT(*) FROM match_audits a JOIN match_book b ON a.match_id = b.id")" -ge 2 ] && echo yes)" "yes"
VERSION=$(cd "$SRC_DIR/server" && tools/data_version.sh)
# 계정 삭제는 n2 컨테이너 안에서 (토큰은 컨테이너의 환경 변수 → curl 설정의 표준 입력, drain.sh와 같은 꼴)
cat > "$WORK/delete_account.sh" <<EOS
#!/bin/sh
cd "$WORK/n2" && exec docker compose exec -T server sh -c 'printf "header = \\"X-Admin-Token: %s\\"\\n" "\$ADMIN_TOKEN" | curl -s -o /dev/null -w "%{http_code}" -K - -X DELETE "http://127.0.0.1:8080/admin/accounts/\$1"' del "\$1"
EOS
python3 cluster-check/shared_state_check.py --ws "$WS" --version "$VERSION" \
  --stop-n1 "cd '$WORK/n1' && docker compose stop server" --start-n1 "cd '$WORK/n1' && docker compose start server" \
  --delete "sh '$WORK/delete_account.sh' {id}" 2>&1 | sed 's/^/  /' | tee "$WORK/shared.txt"
# 파이썬이 예외로 죽어도(소켓 시한 등) 실패로 (pipefail은 아래 grep이 덮으므로 PIPESTATUS로)
[ "${PIPESTATUS[0]}" -eq 0 ] || { echo "실패: shared_state_check.py 비정상 종료"; fail=1; }
grep -q "^  실패" "$WORK/shared.txt" && fail=1
grep -q "logged out here by node n2" <(dc n1 logs server 2>/dev/null) && echo "통과: n1이 n2의 logout 사건을 읽음 (로그)" \
  || { echo "실패: n1 로그에 logout 사건 처리가 없다"; fail=1; }
check "꺼졌다 켜진 n1의 cluster_nodes 줄은 둘뿐" "$(psql "SELECT COUNT(*) FROM cluster_nodes")" "2"

echo "== 드레인"
admin() { (cd "$WORK/n1" && ./drain.sh "$1"); }
echo "  $(admin POST)"
check "n1 /readyz 503" "$(dc n1 exec -T server curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/readyz)" "503"
sleep 5
only2=1
for i in 1 2 3 4 5 6; do
  got=$(python3 cluster-check/ws_probe.py "$WS" | tr -d ' ')
  [ "$got" = n2 ] || only2=0
done
check "드레인 중 새 /ws는 n2로만" "$only2" "1"
check "드레인 중 /ws/n/n1은 그대로 (welcome.draining)" "$(python3 cluster-check/ws_probe.py "$WS/n/n1" | tr -d ' ')" "n1draining"
"$DEPLOY_DIR/rollout.sh" nodes n1 > "$WORK/rollout.txt" 2>&1 || true
sed 's/^/  /' "$WORK/rollout.txt"
grep -q "준비됨" "$WORK/rollout.txt" && grep -q "악수 101" "$WORK/rollout.txt" && echo "통과: rollout n1" \
  || { echo "실패: rollout n1"; fail=1; }
check "다시 만든 n1은 드레인이 풀림" "$(python3 cluster-check/ws_probe.py "$WS/n/n1" | tr -d ' ')" "n1"

echo "== 배포를 중간에 끊으면 드레인을 푼다"
DRAIN_GRACE=30 "$DEPLOY_DIR/rollout.sh" nodes n1 > "$WORK/abort.txt" 2>&1 &
rp=$!
for _ in $(seq 1 60); do grep -q "드레인 시작" "$WORK/abort.txt" && break; sleep 1; done
check "끊기 전 n1 /readyz 503" "$(dc n1 exec -T server curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/readyz)" "503"
kill -TERM "$rp"
wait "$rp" || true
sed 's/^/  /' "$WORK/abort.txt"
check "끊은 뒤 n1 /readyz 200 (드레인 풀림)" "$(dc n1 exec -T server curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/readyz)" "200"

[ $fail = 0 ] && echo "모두 통과" || echo "실패 있음 (로그: 확인 중에만 $WORK)"
exit $fail
