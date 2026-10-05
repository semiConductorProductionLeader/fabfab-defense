#!/usr/bin/env bash
# 백업·되살리기 시험 (구현사항 305 §7). 이 맥의 도커에서, 노드와 같은 backup.sh·backup_lib.sh·restore.sh로:
#   db 컨테이너(표·줄을 만듦) → backup.sh (버킷 없이 / 받는 사람 없이 버킷만 = 실패 / 가짜 S3(s3mock)에 age 암호문·보관 규칙)
#   → restore.sh fetch latest → restore … --target scratch (같은 줄 수), 다른 키·바뀐 파일은 실패, 평문 .dump도 scratch로.
# 끝나면(오류여도) 모두 지운다. 호스트 포트는 열지 않는다. 2~3분.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
DEPLOY_DIR=$(pwd)
TAG=$(openssl rand -hex 3)
PROJ="fabbk-$TAG"
S3="fabbk-s3-$TAG"
S3_IMAGE="${S3_IMAGE:-adobe/s3mock:latest}"
WORK=$(mktemp -d)
ND="$WORK/node"
fail=0
check() { if [ "$2" = "$3" ]; then echo "통과: $1"; else echo "실패: $1 (기대 $3, 받음 $2)"; fail=1; fi; }
ok() { echo "통과: $1"; }
bad() { echo "실패: $1"; fail=1; }
cleanup() {
  docker rm -f "$S3" >/dev/null 2>&1
  (cd "$ND" 2>/dev/null && docker compose down -v --remove-orphans >/dev/null 2>&1)
  docker ps -aq --filter "name=fab-restore-" --filter "label=fabbk=$TAG" | xargs -r docker rm -f >/dev/null 2>&1
  rm -rf "$WORK"
}
trap cleanup EXIT

mkdir -p "$ND"
cp "$DEPLOY_DIR/backup.sh" "$DEPLOY_DIR/backup_lib.sh" "$DEPLOY_DIR/restore.sh" "$ND/"
# 노드 compose의 db와 같은 이미지·설정 (서버 없이)
pg_image=$(sed -n 's/^    image: \(postgres:[^ ]*\).*/\1/p' "$DEPLOY_DIR/node/compose.yaml" | head -1)
cat > "$ND/compose.yaml" <<EOC
services:
  db:
    image: $pg_image
    environment:
      POSTGRES_DB: fabdefense
      POSTGRES_USER: \${DB_USER:-fab}
      POSTGRES_PASSWORD: \${DB_PASSWORD:?}
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -h 127.0.0.1 -U \$\$POSTGRES_USER -d fabdefense"]
      interval: 2s
      timeout: 3s
      retries: 30
EOC
cat > "$ND/.env" <<EOV
COMPOSE_PROJECT_NAME=$PROJ
DB_URL=jdbc:postgresql://db:5432/fabdefense
DB_USER=fab
DB_PASSWORD=bk$(openssl rand -hex 12)
EOV
chmod 600 "$ND/.env"
NET="${PROJ}_default"

echo "== db 컨테이너·가짜 S3"
(cd "$ND" && docker compose up -d --wait db >/dev/null 2>&1) || { echo "실패: db 컨테이너"; exit 1; }
(cd "$ND" && docker compose exec -T db psql -q -U fab -d fabdefense) <<'SQL' || { echo "실패: 표 만들기"; exit 1; }
CREATE TABLE accounts (id VARCHAR(10) PRIMARY KEY, nick TEXT);
INSERT INTO accounts SELECT 'A' || g, '닉네임 ' || g FROM generate_series(1, 37) g;
CREATE TABLE mails (id INT PRIMARY KEY);
INSERT INTO mails SELECT g FROM generate_series(1, 5) g;
SQL
docker run -d --name "$S3" --network "$NET" -e initialBuckets=fabbk -e COM_ADOBE_TESTING_S3MOCK_STORE_INITIAL_BUCKETS=fabbk "$S3_IMAGE" >/dev/null || { echo "실패: s3mock"; exit 1; }

# age 키 (시험용 — 이 폴더에만)
AGE_BIN=$(cd "$ND" && . ./backup_lib.sh && bk_age) || { echo "실패: age 받기"; exit 1; }
"$(dirname "$AGE_BIN")/age-keygen" -o "$WORK/key" 2>/dev/null
"$(dirname "$AGE_BIN")/age-keygen" -o "$WORK/other.key" 2>/dev/null
RCPT=$("$(dirname "$AGE_BIN")/age-keygen" -y "$WORK/key")

echo "== 1. 버킷 없이 (로컬 덤프만)"
out=$(cd "$ND" && ./backup.sh 2>&1); rc=$?
echo "$out" | sed 's/^/  /'
check "끝남" "$rc" 0
grep -q '기계 밖 백업 꺼짐' <<< "$out" && ok "기계 밖 꺼짐 줄" || bad "기계 밖 꺼짐 줄"
f=$(ls -1 "$ND"/backups/fab-*.dump 2>/dev/null | head -1)
[ -n "$f" ] && ok "로컬 덤프 있음" || bad "로컬 덤프 없음"
. "$DEPLOY_DIR/backup_lib.sh"
check "덤프 권한" "$(bk_mode "$f")" 600
check "backups 권한" "$(bk_mode "$ND/backups")" 700

echo "== 2. 버킷은 있는데 받는 사람 공개키가 없음 → 실패"
cat > "$ND/backup.env" <<EOB
BACKUP_S3_BUCKET=fabbk
BACKUP_S3_ACCESS_KEY_ID=test
BACKUP_S3_SECRET_ACCESS_KEY=test-secret
BACKUP_S3_ENDPOINT=http://$S3:9090
EOB
n0=$(ls -1 "$ND"/backups/fab-*.dump | wc -l | tr -d ' ')
out=$(cd "$ND" && BACKUP_DOCKER_NET=$NET ./backup.sh 2>&1); rc=$?
check "실패로 끝남" "$rc" 1
grep -q '평문은 올리지 않는다' <<< "$out" && ok "까닭 줄" || bad "까닭 줄: $out"
check "덤프를 만들지 않음" "$(ls -1 "$ND"/backups/fab-*.dump | wc -l | tr -d ' ')" "$n0"

echo "== 3. 가짜 S3에 암호문 — 세 번, 매일 2개만 남김"
cat >> "$ND/backup.env" <<EOB
BACKUP_AGE_RECIPIENT=$RCPT
BACKUP_KEEP_DAILY=2
BACKUP_KEEP_WEEKLY=8
EOB
for s in 20261001-1915 20261002-1915 20261003-1915; do
  out=$(cd "$ND" && BACKUP_DOCKER_NET=$NET BACKUP_STAMP=$s ./backup.sh 2>&1); rc=$?
  echo "$out" | sed 's/^/  /'
  check "백업 $s" "$rc" 0
done
keys=$(cd "$ND" && . ./backup_lib.sh && BACKUP_DOCKER_NET=$NET && export BACKUP_DOCKER_NET && bk_s3_load && { bk_list daily/; bk_list weekly/; })
echo "$keys" | sed 's/^/  버킷: /'
check "매일 2개 (오래된 것 지움)" "$(grep -c '^fabdefense/daily/' <<< "$keys")" 2
grep -q 'daily/fab-20261001-1915' <<< "$keys" && bad "가장 오래된 매일이 남음" || ok "가장 오래된 매일 지움"
check "주간 1개" "$(grep -c '^fabdefense/weekly/fab-[0-9]\{4\}-W[0-9][0-9]\.dump\.age$' <<< "$keys")" 1
ls "$ND"/backups/*.age >/dev/null 2>&1 && bad "로컬에 암호문이 남음" || ok "로컬 암호문 지움"

echo "== 4. fetch latest → scratch 되살리기"
(cd "$ND" && BACKUP_DOCKER_NET=$NET ./restore.sh fetch latest > "$WORK/latest.age" 2>"$WORK/fetch.err"); rc=$?
check "fetch" "$rc" 0
grep -q 'daily/fab-20261003-1915' "$WORK/fetch.err" && ok "가장 새 것을 받음" || bad "받은 것: $(cat "$WORK/fetch.err")"
check "암호문 머리" "$(head -c 21 "$WORK/latest.age")" "age-encryption.org/v1"
grep -q '닉네임' "$WORK/latest.age" && bad "암호문에 평문이 보임" || ok "암호문에 평문 없음"
out=$("$DEPLOY_DIR/restore.sh" restore "$WORK/latest.age" --identity "$WORK/key" 2>&1); rc=$?
echo "$out" | sed 's/^/  /'
check "restore scratch" "$rc" 0
grep -q '^  accounts 37$' <<< "$out" && ok "accounts 37줄" || bad "accounts 줄 수"
grep -q '^  mails 5$' <<< "$out" && ok "mails 5줄" || bad "mails 줄 수"
check "scratch 컨테이너 치움" "$(docker ps -aq --filter name=fab-restore- | wc -l | tr -d ' ')" 0

echo "== 5. 표준 입력·다른 키·바뀐 파일·평문 덤프"
out=$("$DEPLOY_DIR/restore.sh" restore - --identity "$WORK/key" < "$WORK/latest.age" 2>&1); rc=$?
check "표준 입력" "$rc" 0
"$DEPLOY_DIR/restore.sh" restore "$WORK/latest.age" --identity "$WORK/other.key" >/dev/null 2>&1; rc=$?
check "다른 키는 실패" "$rc" 1
cp "$WORK/latest.age" "$WORK/bad.age"
sz=$(wc -c < "$WORK/bad.age" | tr -d ' ')
printf 'X' | dd of="$WORK/bad.age" bs=1 seek=$((sz - 10)) conv=notrunc 2>/dev/null
"$DEPLOY_DIR/restore.sh" restore "$WORK/bad.age" --identity "$WORK/key" >/dev/null 2>&1; rc=$?
check "바뀐 파일은 실패" "$rc" 1
f=$(ls -1t "$ND"/backups/fab-*.dump | head -1)
out=$("$DEPLOY_DIR/restore.sh" restore "$f" 2>&1); rc=$?
check "평문 덤프 scratch" "$rc" 0
grep -q '^  accounts 37$' <<< "$out" && ok "평문 accounts 37줄" || bad "평문 accounts 줄 수"

echo
if [ $fail = 0 ]; then echo "모두 통과"; else echo "실패 있음"; fi
exit $fail
