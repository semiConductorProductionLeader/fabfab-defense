#!/usr/bin/env bash
# 노드를 관리형 PostgreSQL(빈 DB)로 바꾸기 리허설 (구현사항 276 §6). 이 맥의 도커에서, 운영 노드와 같은
# node/compose.yaml·drain.sh·backup.sh·switch_db.sh로 "컨테이너 DB → TLS를 켠 빈 PostgreSQL"로 바꿔 본다. 끝나면(오류여도) 모두 지운다.
#   TARGET_PG="17 16" (기본): "관리형 DB" 판 — Lightsail이 주는 메이저가 17이든 16이든
#   IMAGE=<이미 빌드한 서버 이미지>면 빌드를 건너뛴다 (그 이미지는 지우지 않는다)
# 호스트에는 서버의 빈 포트 하나(127.0.0.1)만 연다. 8080은 건드리지 않는다.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
DEPLOY_DIR=$(pwd)
SRC_DIR=$(cd .. && pwd)
TAG=$(openssl rand -hex 3)
OWN_IMAGE=""
if [ -z "${IMAGE:-}" ]; then IMAGE="fabsw-server:$TAG"; OWN_IMAGE=1; fi
TARGET_PG="${TARGET_PG:-17 16}"
WORK=$(mktemp -d)
LOG="$WORK/all.log"
fail=0
check() { if [ "$2" = "$3" ]; then echo "통과: $1"; else echo "실패: $1 (기대 $3, 받음 $2)"; fail=1; fi; }
ok() { echo "통과: $1"; }
bad() { echo "실패: $1"; fail=1; }
CUR_PROJ="" CUR_TGT=""
# 바꾼 뒤 .env에 COMPOSE_PROFILES가 없어도 db까지 내린다 (--profile local-db)
#  새 DB 컨테이너가 프로젝트 네트워크에 붙어 있으면 네트워크가 안 지워지므로 그것부터
teardown() {
  [ -n "$CUR_TGT" ] && docker rm -f "$CUR_TGT" >/dev/null 2>&1
  [ -n "$CUR_PROJ" ] && (cd "$WORK/node" && docker compose --profile local-db down -v --remove-orphans >/dev/null 2>&1)
  CUR_PROJ="" CUR_TGT=""
}
cleanup() {
  teardown
  [ -n "$OWN_IMAGE" ] && docker image rm "$IMAGE" >/dev/null 2>&1
  rm -rf "$WORK"
}
trap cleanup EXIT

if [ -n "$OWN_IMAGE" ]; then
  echo "== 이미지 빌드 ($IMAGE)"
  docker build -q -f "$DEPLOY_DIR/Dockerfile" -t "$IMAGE" "$SRC_DIR" >/dev/null || { echo "실패: 이미지 빌드"; exit 1; }
fi

one() {  # 새 DB 메이저
  local v=$1
  local proj="fabsw-$TAG-$v" tgt="fabsw-tgt-$TAG-$v" port pw_old pw_new pw_adm token nd="$WORK/node" rc
  echo
  echo "======== 새 DB = PostgreSQL $v ========"
  port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
  pw_old="old$(openssl rand -hex 12)"; pw_new="new$(openssl rand -hex 12)"; pw_adm="adm$(openssl rand -hex 12)"
  token="tok$(openssl rand -hex 20)"  # 305 §6: 32자 이상
  rm -rf "$nd"; mkdir -p "$nd"
  cp "$DEPLOY_DIR/node/compose.yaml" "$DEPLOY_DIR/node/drain.sh" "$DEPLOY_DIR/backup.sh" "$DEPLOY_DIR/backup_lib.sh" "$DEPLOY_DIR/switch_db.sh" "$nd/"
  cp "$DEPLOY_DIR/switch-check/node.override.yaml" "$nd/compose.override.yaml"
  cat > "$nd/.env" <<EOV
COMPOSE_PROJECT_NAME=$proj
CHECK_PORT=$port
NODE_ID=n1
NODE_BIND=127.0.0.1
SERVER_IMAGE=$IMAGE
COMPOSE_PROFILES=local-db
DB_URL=jdbc:postgresql://db:5432/fabdefense
DB_USER=fab
DB_PASSWORD=$pw_old
ADMIN_TOKEN=$token
IAP_GOOGLE_TEST_PURCHASES=true
ECON_MINTURNMS=0
EOV
  chmod 600 "$nd/.env"
  CUR_PROJ=$proj
  echo "== 노드 띄우기 (local-db)"
  (cd "$nd" && docker compose up -d) >> "$LOG" 2>&1 || { bad "노드 띄우기"; return; }
  ready() { [ "$(cd "$nd" && docker compose exec -T server curl -fs http://127.0.0.1:8080/readyz 2>/dev/null)" = ready ]; }
  for _ in $(seq 1 90); do ready && break; sleep 2; done
  ready && ok "노드 준비 (컨테이너 DB)" || { bad "노드 준비"; (cd "$nd" && docker compose logs --tail 30 server); return; }

  echo "== \"관리형 DB\" 컨테이너 (PostgreSQL $v, TLS 켬, 빈 DB, 마스터 fab은 슈퍼유저 아님)"
  CUR_TGT=$tgt
  docker run -d --name "$tgt" -e POSTGRES_USER=admin -e POSTGRES_PASSWORD="$pw_adm" "postgres:$v" \
    -c ssl=on -c ssl_cert_file=/etc/ssl/certs/ssl-cert-snakeoil.pem -c ssl_key_file=/etc/ssl/private/ssl-cert-snakeoil.key \
    >> "$LOG" 2>&1 || { bad "새 DB 컨테이너"; return; }
  for _ in $(seq 1 60); do docker exec "$tgt" pg_isready -U admin >/dev/null 2>&1 && break; sleep 1; done
  sleep 2
  docker exec -i "$tgt" psql -X -q -v ON_ERROR_STOP=1 -U admin -d postgres >> "$LOG" 2>&1 <<SQL || { bad "새 DB 준비"; return; }
CREATE ROLE fab LOGIN PASSWORD '$pw_new';
CREATE DATABASE fabdefense OWNER fab;
SQL
  docker network connect --alias managed-db "${proj}_default" "$tgt" || { bad "새 DB 네트워크"; return; }
  tq() { docker exec "$tgt" psql -X -At -U fab -d fabdefense -c "$1" 2>/dev/null; }
  oq() { (cd "$nd" && docker compose exec -T db psql -X -At -U fab -d fabdefense -c "$1" 2>/dev/null); }

  echo "== 옛 DB에 데이터 (릴레이 봇 2판)"
  (cd "$SRC_DIR/server" && tools/load_test.sh relay --pairs 2 --turns 100 --url "ws://127.0.0.1:$port/ws") > "$WORK/relay1.txt" 2>&1 && ok "릴레이 2판 (옛 DB)" || { bad "릴레이"; tail -20 "$WORK/relay1.txt"; }
  local acc_old
  acc_old=$(oq "SELECT count(*) FROM accounts")
  [ "${acc_old:-0}" -ge 4 ] && ok "옛 DB 계정 $acc_old" || bad "옛 DB 계정 ($acc_old)"

  local sw=(env PG_NET="${proj}_default" DRAIN_GRACE=2 READY_TIMEOUT=180 ./switch_db.sh)
  echo "== sslmode 없는 NEW_DB_URL은 멈춘다"
  printf 'NEW_DB_URL=jdbc:postgresql://managed-db:5432/fabdefense\nNEW_DB_USER=fab\nNEW_DB_PASSWORD=%s\n' "$pw_new" >> "$nd/.env"
  (cd "$nd" && "${sw[@]}" check) > "$WORK/nossl.txt" 2>&1 && bad "sslmode 없이 통과함" || \
    { grep -q "sslmode=require" "$WORK/nossl.txt" && ok "sslmode 없으면 멈춤" || { bad "sslmode 검사 글"; cat "$WORK/nossl.txt"; }; }
  grep -v '^NEW_DB_URL=' "$nd/.env" > "$nd/.env.t"; cat "$nd/.env.t" > "$nd/.env"; rm -f "$nd/.env.t"
  printf 'NEW_DB_URL=jdbc:postgresql://managed-db:5432/fabdefense?sslmode=require\n' >> "$nd/.env"
  cat "$WORK/nossl.txt" >> "$LOG"

  echo "== check (바꾸는 것 없음)"
  local env_before
  env_before=$(shasum "$nd/.env")
  (cd "$nd" && "${sw[@]}" check) > "$WORK/check.txt" 2>&1; rc=$?
  sed 's/^/  /' "$WORK/check.txt"; cat "$WORK/check.txt" >> "$LOG"
  check "check 끝남" "$rc" "0"
  grep -q "TLS 확인" "$WORK/check.txt" && ok "새 DB TLS 연결" || bad "TLS 확인 글"
  grep -q "표 만들기 권한 있음" "$WORK/check.txt" && ok "표 만들기 권한 확인" || bad "권한 확인 글"
  check "check 뒤 .env 그대로" "$(shasum "$nd/.env")" "$env_before"
  check "check 뒤 새 DB 비어 있음" "$(tq "SELECT count(*) FROM information_schema.tables WHERE table_schema='public'")" "0"

  echo "== run --yes (빈 DB로)"
  (cd "$nd" && "${sw[@]}" run --yes) > "$WORK/run.txt" 2>&1; rc=$?
  sed 's/^/  /' "$WORK/run.txt"; cat "$WORK/run.txt" >> "$LOG"
  check "run 끝남" "$rc" "0"
  check ".env에 COMPOSE_PROFILES 없음" "$(grep -c '^COMPOSE_PROFILES=' "$nd/.env")" "0"
  check ".env에 NEW_DB_* 없음" "$(grep -c '^NEW_DB_' "$nd/.env")" "0"
  check ".env DB_URL = 새 DB" "$(grep '^DB_URL=' "$nd/.env")" "DB_URL=jdbc:postgresql://managed-db:5432/fabdefense?sslmode=require"
  check ".env 권한 600" "$(stat -f '%Lp' "$nd/.env")" "600"
  ls "$nd"/.env.before-switch-* >/dev/null 2>&1 && ok ".env.before-switch 남음" || bad ".env.before-switch 없음"
  ready && ok "새 DB로 준비" || bad "새 DB로 준비 안 됨"
  local tables
  tables=$(tq "SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'")
  check "서버가 빈 DB에 표를 모두 만듦" "$tables" "20"
  check "새 DB 계정 0 (데이터 안 옮김)" "$(tq "SELECT count(*) FROM accounts")" "0"
  local jdbc
  jdbc=$(tq "SELECT count(*) FROM pg_stat_ssl s JOIN pg_stat_activity a USING (pid) WHERE a.application_name='PostgreSQL JDBC Driver' AND s.ssl")
  [ "${jdbc:-0}" -gt 0 ] && ok "서버가 새 DB에 TLS로 붙음 ($jdbc)" || bad "새 DB에 서버 TLS 연결 없음"
  check "서버 연결 중 TLS 아닌 것 없음" "$(tq "SELECT count(*) FROM pg_stat_ssl s JOIN pg_stat_activity a USING (pid) WHERE a.application_name='PostgreSQL JDBC Driver' AND NOT s.ssl")" "0"

  echo "== 바꾼 뒤 봇 1판 → 새 DB만 늘어남"
  (cd "$SRC_DIR/server" && tools/load_test.sh relay --pairs 1 --turns 100 --url "ws://127.0.0.1:$port/ws") > "$WORK/relay2.txt" 2>&1 && ok "릴레이 1판 (새 DB)" || { bad "릴레이 (새 DB)"; tail -20 "$WORK/relay2.txt"; }
  check "새 DB 계정 2" "$(tq "SELECT count(*) FROM accounts")" "2"
  check "옛 DB 계정 그대로" "$(oq "SELECT count(*) FROM accounts")" "$acc_old"

  echo "== backup.sh (관리형 쪽)"
  (cd "$nd" && PG_NET="${proj}_default" ./backup.sh) > "$WORK/backup.txt" 2>&1; rc=$?
  sed 's/^/  /' "$WORK/backup.txt"
  check "backup.sh 끝남" "$rc" "0"
  grep -q "관리형 managed-db" "$WORK/backup.txt" && ok "관리형을 골랐다 (db 컨테이너가 살아 있어도)" || bad "백업 종류"
  local bf
  bf=$(ls -1t "$nd"/backups/fab-*.dump 2>/dev/null | head -1)
  if [ -n "$bf" ] && docker run --rm -i postgres:17-alpine pg_restore -l < "$bf" | grep -q "TABLE DATA public accounts"; then
    ok "백업 덤프가 읽힌다 (accounts 데이터)"
  else bad "백업 덤프"; fi

  echo "== rollback --yes"
  (cd "$nd" && "${sw[@]}" rollback --yes) > "$WORK/rb.txt" 2>&1; rc=$?
  sed 's/^/  /' "$WORK/rb.txt"; cat "$WORK/rb.txt" >> "$LOG"
  check "rollback 끝남" "$rc" "0"
  check ".env DB_URL = 옛 DB" "$(grep '^DB_URL=' "$nd/.env")" "DB_URL=jdbc:postgresql://db:5432/fabdefense"
  ready && ok "옛 DB로 준비" || bad "옛 DB로 준비 안 됨"
  jdbc=$(oq "SELECT count(*) FROM pg_stat_activity WHERE usename='fab' AND application_name='PostgreSQL JDBC Driver'")
  [ "${jdbc:-0}" -gt 0 ] && ok "서버가 옛 DB에 붙음 ($jdbc)" || bad "옛 DB에 서버 연결 없음"

  echo "== 다시 run (새 DB에 표가 이미 있음 → 그대로 씀)"
  (cd "$nd" && "${sw[@]}" run --yes) > "$WORK/run2.txt" 2>&1; rc=$?
  cat "$WORK/run2.txt" >> "$LOG"
  check "다시 run 끝남" "$rc" "0"
  ready && ok "다시 새 DB로 준비" || bad "다시 준비"
  check "새 DB 계정 그대로 2" "$(tq "SELECT count(*) FROM accounts")" "2"

  echo "== 출력에 비밀번호가 없다"
  if grep -qF -e "$pw_new" -e "$pw_old" -e "$token" "$LOG" "$WORK"/*.txt; then bad "출력에 비밀번호가 보인다"; else ok "출력에 비밀번호 없음"; fi
  teardown
}

for v in $TARGET_PG; do one "$v"; done
echo
leftover=$(( $(docker ps -aq --filter "name=fabsw-$TAG" | wc -l) + $(docker network ls -q --filter "name=fabsw-$TAG" | wc -l) ))
[ "$leftover" = 0 ] && ok "판마다 컨테이너·네트워크를 모두 내림" || bad "컨테이너·네트워크 ${leftover}개가 남았다"
[ $fail = 0 ] && echo "모두 통과" || echo "실패 있음"
exit $fail
