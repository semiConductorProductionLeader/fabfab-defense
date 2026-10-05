#!/usr/bin/env bash
# 운영 이미지·compose를 이 맥에서 띄워 확인한다 (구현사항 238 §9). 끝나면(오류여도) 내리고 볼륨까지 지운다.
#  1) 서버 healthz (직접 18080, Caddy 18443 — 내부 인증서라 -k)
#  2) Caddy가 /admin을 막는다 (404)
#  3) 릴레이 부하 테스트 몇 판 (--url ws://127.0.0.1:18080/ws)
#  4) 같은 녹화를 맥 Godot과 컨테이너(리눅스) Godot으로 재생 → 결과(outcome·wave·final_hash) 같음 (읽기 전용 컨테이너, 287 §5)
set -uo pipefail
cd "$(dirname "$0")"
DEPLOY_DIR=$(pwd)
CLIENT_DIR=$(cd ../client && pwd)
GODOT="${GODOT:-$(ls -d /Applications/Godot*.app | head -1)/Contents/MacOS/Godot}"
WORK=$(mktemp -d)
ENVF="$WORK/check.env"
cat > "$ENVF" <<EOV
DOMAIN=localhost
COMPOSE_PROFILES=local-db
DB_URL=jdbc:postgresql://db:5432/fabdefense
DB_USER=fab
DB_PASSWORD=check-$(openssl rand -hex 8)
ADMIN_TOKEN=check-$(openssl rand -hex 20)
IAP_GOOGLE_TEST_PURCHASES=true
EOV
DC=(docker compose -p fabcheck --env-file "$ENVF" -f compose.prod.yaml -f compose.check.yaml)
export SERVER_ENV_FILE="$ENVF" COMPOSE_PROFILES=local-db
fail=0
check() { if [ "$2" = "$3" ]; then echo "통과: $1"; else echo "실패: $1 (기대 $3, 받음 $2)"; fail=1; fi; }
cleanup() { "${DC[@]}" down -v --remove-orphans >/dev/null 2>&1; rm -rf "$WORK"; }
trap cleanup EXIT

"${DC[@]}" up -d --build || { echo "실패: 띄우기"; exit 1; }
for i in $(seq 1 60); do curl -fs http://127.0.0.1:18080/healthz >/dev/null && break; sleep 2; done
check "healthz (서버)" "$(curl -s http://127.0.0.1:18080/healthz)" "ok"
for i in $(seq 1 30); do curl -kfs https://localhost:18443/healthz >/dev/null && break; sleep 2; done
check "healthz (Caddy HTTPS)" "$(curl -ks https://localhost:18443/healthz)" "ok"
check "Caddy가 /admin 막음" "$(curl -ks -o /dev/null -w '%{http_code}' https://localhost:18443/admin/mail)" "404"

(cd ../server && tools/load_test.sh relay --pairs 5 --turns 200 --url ws://127.0.0.1:18080/ws) > "$WORK/relay.txt" 2>&1
grep -q "통과" "$WORK/relay.txt" && echo "통과: 릴레이 5판" || { echo "실패: 릴레이"; tail -20 "$WORK/relay.txt"; fail=1; }

REC="$WORK/rec.json"
# 새 작업 폴더면 가져오기가 없어 스크립트가 파싱되지 않는다
[ -d "$CLIENT_DIR/.godot" ] || "$GODOT" --headless --path "$CLIENT_DIR" --import >/dev/null 2>&1
"$GODOT" --headless --path "$CLIENT_DIR" -s res://tools/make_load_recording.gd -- "$REC" >/dev/null 2>&1
key() { grep VERIFY_RESULT | head -1 | python3 -c 'import json,sys; d=json.loads(sys.stdin.read().split(" ",1)[1]); print(d["outcome"], d["wave"], d["final_hash"], d["data_hash"])'; }
mac=$("$GODOT" --headless --path "$CLIENT_DIR" -s res://tools/verify_replay.gd -- "$REC" 2>/dev/null | key)
# 서버는 읽기 전용 + tmpfs /tmp (287 §5) — docker cp는 tmpfs에 넣지 못하니 표준 입력으로 넣는다
"${DC[@]}" exec -T server sh -c 'cat > /tmp/rec.json' < "$REC"
lin=$("${DC[@]}" exec -T server godot --headless --path /app/client -s res://tools/verify_replay.gd -- /tmp/rec.json 2>/dev/null | key)
check "서버 컨테이너 읽기 전용" "$("${DC[@]}" exec -T server sh -c 'touch /app/x 2>/dev/null && echo rw || echo ro')" "ro"
echo "재생 결과 맥: $mac / 컨테이너: $lin"
if [ -n "$mac" ]; then check "맥·리눅스 재생 결과 같음" "$lin" "$mac"; else echo "실패: 맥 재생"; fail=1; fi

[ $fail = 0 ] && echo "모두 통과" || echo "실패 있음"
exit $fail
