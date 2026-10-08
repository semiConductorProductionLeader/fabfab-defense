#!/usr/bin/env bash
# 운영 DB 백업 (구현사항 238 §6, 248 §10, 276 §4, 305 §2). 한 대 VM(compose.prod.yaml) 또는 노드 폴더(~/fab/node, compose.yaml)에서 하루 한 번.
#   cron은 배포(rollout.sh)가 backup.env의 BACKUP_SCHEDULE로 맞춘다 (305 §2-5):
#   15 19 * * * cd $HOME/fab/node && ./backup.sh >> backups/backup.log 2>&1 # fab-backup
# 1) 덤프: .env의 DB_URL로 고른다 — 호스트가 db면 이 기계의 db 컨테이너, 아니면 관리형 PostgreSQL.
#    (관리형으로 옮긴 뒤에도 db 컨테이너가 되돌리기용으로 살아 있을 수 있다 — 컨테이너가 있는지로 고르면 옛 DB를 백업한다)
#    관리형은 일회용 컨테이너(PG_CLIENT_IMAGE)의 pg_dump. 비밀번호는 PGPASSWORD 환경 변수로만. PG_NET: 그 컨테이너의 도커 네트워크 (기본 bridge)
#    -Fc(custom 형식)는 이미 압축한다 — 따로 gzip하지 않는다.
# 2) 검사: pg_restore -l 목차에 accounts 표 데이터가 있어야 한다.
# 3) 로컬: backups/fab-<UTC>.dump (600), 최근 KEEP(기본 7)개.
# 4) 기계 밖 (backup.env에 BACKUP_S3_BUCKET이 있을 때): age 공개키(BACKUP_AGE_RECIPIENT)로 암호화 → 버킷 daily/ (그 ISO 주 첫 백업은 weekly/에도)
#    → 크기 확인 → daily 14·weekly 8개만 남김. 개인키는 노드에 없다 (맥 ~/.config/fabfab/backup.key + 오프라인 사본).
# 5) 슬랙 (315 §6, SLACK_WEBHOOK_URL이 backup.env나 .env에 있을 때): 실패하면 🔥 한 줄, 일요일(UTC) 성공은 ✅ 주간 한 줄. 웹훅은 찍지 않는다.
# 되살리기: restore.sh (README §7-1). 노드가 여럿이면 BACKUP_SCHEDULE은 한 노드에만.
set -euo pipefail
cd "$(dirname "$0")"
umask 077
# shellcheck source=backup_lib.sh
. ./backup_lib.sh
KEEP="${KEEP:-7}"
CF=compose.prod.yaml
[ -f "$CF" ] || CF=compose.yaml

# 실패 까닭은 EXIT 트랩이 슬랙에 보낸다 (315 §6). fail의 글에는 비밀이 없다 (이름·크기·객체 이름만)
why=""
fail() { why="$*"; echo "$(bk_ts) 실패: $*" >&2; exit 1; }
host=$(hostname -s 2>/dev/null || hostname)
done_msg=""
out=""
enc=""
on_exit() {
  local rc=$?
  [ -z "$out" ] || rm -f "$out.part" ${enc:+"$enc"}
  if [ "$rc" != 0 ]; then
    bk_slack "🔥 백업 실패 ($host) — ${why:-종료 코드 $rc}"
  elif [ -n "$done_msg" ] && [ "$(date -u +%u)" = 7 ]; then
    bk_slack "✅ 백업 정상 (주간, $host) — $done_msg"
  fi
}
trap on_exit EXIT

url=$(bk_file_val DB_URL .env)
re='^jdbc:postgresql://([A-Za-z0-9.-]+)(:([0-9]+))?/([A-Za-z0-9_]+)(\?(.*))?$'
mkdir -p backups
chmod 700 backups
stamp=${BACKUP_STAMP:-$(date -u +%Y%m%d-%H%M)}  # BACKUP_STAMP: 시험(backup_check.sh)만
[[ "$stamp" =~ ^[0-9]{8}-[0-9]{4}$ ]] || fail "BACKUP_STAMP 모양: YYYYmmdd-HHMM"
out="backups/fab-$stamp.dump"
PG_IMAGE="${PG_CLIENT_IMAGE:-$BK_PG_IMAGE_DEFAULT}"

# 기계 밖 설정을 먼저 본다 — 틀렸으면 덤프 전에 멈춘다 (평문을 밖으로 보내지 않는다)
offsite=0
rc=0
bk_s3_load || rc=$?
if [ "$rc" = 0 ]; then
  offsite=1
  recipient=$(bk_conf BACKUP_AGE_RECIPIENT)
  [[ "$recipient" =~ ^age1[a-z0-9]{50,}$ ]] || fail "BACKUP_S3_BUCKET이 있는데 BACKUP_AGE_RECIPIENT(age1…)가 없거나 틀림 — 평문은 올리지 않는다"
  keep_daily=$(bk_conf BACKUP_KEEP_DAILY 14)
  keep_weekly=$(bk_conf BACKUP_KEEP_WEEKLY 8)
  [[ "$keep_daily" =~ ^[1-9][0-9]*$ && "$keep_weekly" =~ ^[1-9][0-9]*$ ]] || fail "BACKUP_KEEP_DAILY·WEEKLY는 1 이상 숫자"
  AGE_BIN=$(bk_age) || fail "age를 준비하지 못했다"
elif [ "$rc" != 1 ]; then
  fail "backup.env 버킷 설정이 틀림"
fi

if [ -z "$url" ] || { [[ "$url" =~ $re ]] && [ "${BASH_REMATCH[1]}" = db ]; }; then
  # 이 기계의 db 컨테이너 (DB_URL이 없는 238 한 대 구성도 여기)
  if [ -z "$(docker compose -f "$CF" ps -q db 2>/dev/null)" ]; then
    fail "DB_URL이 db 컨테이너인데 db 컨테이너가 없다"
  fi
  docker compose -f "$CF" exec -T db sh -c 'pg_dump -U "$POSTGRES_USER" -d fabdefense -Fc' > "$out.part"
  kind="컨테이너"
else
  [[ "$url" =~ $re ]] || fail "DB_URL 모양이 틀림"
  host=${BASH_REMATCH[1]} port=${BASH_REMATCH[3]:-5432} db=${BASH_REMATCH[4]} q=${BASH_REMATCH[6]}
  libpq="postgresql://$host:$port/$db${q:+?$q}"
  user=$(bk_file_val DB_USER .env)
  [[ "$user" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || fail "DB_USER 모양이 틀림"
  export PGPASSWORD
  PGPASSWORD=$(bk_file_val DB_PASSWORD .env)
  args=(--rm --network "${PG_NET:-bridge}" -e PGPASSWORD -e PGCONNECT_TIMEOUT=10)
  [ -d secrets ] && args+=(-v "$(pwd)/secrets:/run/secrets:ro")
  # pg_dump는 서버보다 낮은 메이저면 안 된다
  sv=$(docker run "${args[@]}" "$PG_IMAGE" psql -X -At -U "$user" -d "$libpq" -c 'SHOW server_version_num' < /dev/null)
  cv=$(docker run "${args[@]}" "$PG_IMAGE" pg_dump --version < /dev/null | awk '{print $NF}')
  if [ $((sv / 10000)) -gt "${cv%%.*}" ]; then
    fail "서버 PostgreSQL $((sv / 10000))이 pg_dump $cv보다 높다 — PG_CLIENT_IMAGE=postgres:$((sv / 10000))-alpine"
  fi
  docker run "${args[@]}" "$PG_IMAGE" pg_dump -U "$user" -d "$libpq" -Fc < /dev/null > "$out.part"
  kind="관리형 $host"
fi

# 목차 검사: 깨진·빈 덤프를 남기거나 올리지 않는다
toc=$(docker run --rm -i "$PG_IMAGE" pg_restore -l < "$out.part") || fail "덤프 목차를 읽지 못했다 (깨진 덤프)"
grep -q 'TABLE DATA public accounts ' <<< "$toc" || fail "덤프에 accounts 표 데이터가 없다"
mv "$out.part" "$out"
size=$(du -h "$out" | cut -f1)
msg="백업 ($kind) $out ($size)"

if [ "$offsite" = 1 ]; then
  name="fab-$stamp.dump.age"
  enc="backups/$name"
  "$AGE_BIN" -r "$recipient" -o "$enc" "$out" || fail "암호화"
  daily="${BK_PREFIX}daily/$name"
  bk_aws "$(pwd)/backups" s3 cp --only-show-errors "/w/$name" "s3://$BK_BUCKET/$daily" < /dev/null || fail "올리기 ($daily)"
  want=$(wc -c < "$enc" | tr -d ' ')
  got=$(bk_aws - s3api head-object --bucket "$BK_BUCKET" --key "$daily" --query ContentLength --output text < /dev/null) \
    || fail "올린 것 확인 ($daily)"
  [ "$got" = "$want" ] || fail "올린 크기가 다르다 ($daily: $got ≠ $want)"
  msg+=", 올림 s3://$BK_BUCKET/$daily"
  # 그 ISO 주의 첫 성공 백업을 주간으로 (일요일 하루를 놓쳐도 주간이 비지 않게)
  weekly="${BK_PREFIX}weekly/fab-$(date -u +%G-W%V).dump.age"
  if ! bk_aws - s3api head-object --bucket "$BK_BUCKET" --key "$weekly" < /dev/null > /dev/null 2>&1; then
    bk_aws "$(pwd)/backups" s3 cp --only-show-errors "/w/$name" "s3://$BK_BUCKET/$weekly" < /dev/null || fail "올리기 ($weekly)"
    msg+=", 주간 $weekly"
  fi
  # 보관: 이름이 시각 순 — 오래된 것부터 지운다 (올림이 성공한 뒤에만)
  removed=0
  for pair in "daily/:$keep_daily" "weekly/:$keep_weekly"; do
    sub=${pair%%:*} keep=${pair#*:}
    keys=$(bk_list "$sub") || { echo "$(bk_ts) 경고: $sub 목록을 못 받아 보관 정리를 건너뜀" >&2; continue; }
    old=$(printf '%s\n' "$keys" | awk -v k="$keep" 'NF { a[++n] = $0 } END { for (i = 1; i <= n - k; i++) print a[i] }')
    for k in $old; do
      bk_aws - s3 rm --only-show-errors "s3://$BK_BUCKET/$k" < /dev/null && removed=$((removed + 1)) \
        || echo "$(bk_ts) 경고: 지우기 실패 $k" >&2
    done
  done
  msg+=", 지움 $removed"
  rm -f "$enc"
  enc=""
else
  msg+=", 기계 밖 백업 꺼짐 (backup.env에 BACKUP_S3_BUCKET 없음)"
fi

echo "$(bk_ts) $msg"
done_msg="$msg"
# 오래된 로컬 덤프부터 지운다 (migrate-*·old-*.dump는 남긴다)
ls -1t backups/fab-*.dump | tail -n +"$((KEEP + 1))" | xargs -r rm -f
chmod 600 backups/* 2>/dev/null || true
