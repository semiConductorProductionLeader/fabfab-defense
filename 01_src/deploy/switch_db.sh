#!/usr/bin/env bash
# 노드를 컨테이너 DB → 관리형 PostgreSQL(빈 DB)로 바꾸기 (구현사항 276 §3). 노드 폴더(~/fab/node)에서:
#   ./switch_db.sh check                  # 아무것도 바꾸지 않고 검사만 (= run --dry-run)
#   ./switch_db.sh run [--yes] [--no-drain]
#   ./switch_db.sh rollback [--yes] [--no-drain]
# 데이터는 옮기지 않는다 (출시 전, 개발자 결정 2026-10-03): 새 DB는 빈 채로 시작하고 표는 서버가 켜질 때 만든다.
# 먼저 .env에 직접 세 줄을 더한다 (비밀번호는 여기에만):
#   NEW_DB_URL=jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require
#   NEW_DB_USER=fab
#   NEW_DB_PASSWORD=<콘솔에서 정한 비밀번호>
# run: 검사 → 확인 → 드레인 → .env 바꿈(.env.before-switch-* 남김: COMPOSE_PROFILES 지움, DB_* = NEW_DB_*, NEW_DB_* 지움)
#      → 서버 다시 만듦 → /readyz 200·새 DB에 서버 연결·서버가 만든 표 확인. 안 되면 저절로 옛 DB로 되돌린다.
#      db 컨테이너·볼륨은 건드리지 않는다 (되돌리기용 — 한동안 두었다가 README §8-5로 치운다).
# rollback: 가장 최근 .env.before-switch-*로 (바꾼 뒤 새 DB에 쓰인 것은 옛 DB에 없다).
# 환경 변수: DRAIN_TIMEOUT(기본 3600)·DRAIN_GRACE(20)·READY_TIMEOUT(180)·PG_NET(psql 컨테이너 네트워크, 기본 bridge)·DOMAIN(끝에 https://<DOMAIN>/healthz)
# 비밀번호는 출력하지 않는다 (셸 추적을 켜지 않음, psql에는 PGPASSWORD 환경 변수로만 — 명령줄에 값이 없다).
set -euo pipefail
cd "$(dirname "$0")"
HERE=$(pwd)

usage() { sed -n '2,5p' "$0"; exit 2; }
CMD="${1:-}"
[ $# -gt 0 ] && shift
YES="" NO_DRAIN="" DRY=""
for a in "$@"; do
  case "$a" in
    --yes) YES=1 ;;
    --no-drain) NO_DRAIN=1 ;;
    --dry-run) DRY=1 ;;
    *) usage ;;
  esac
done
case "$CMD" in
  check) CMD=run; DRY=1 ;;
  run|rollback) ;;
  *) usage ;;
esac
DRAIN_TIMEOUT="${DRAIN_TIMEOUT:-3600}"
DRAIN_GRACE="${DRAIN_GRACE:-20}"
READY_TIMEOUT="${READY_TIMEOUT:-180}"
for v in DRAIN_TIMEOUT DRAIN_GRACE READY_TIMEOUT; do
  [[ "${!v}" =~ ^[0-9]+$ ]] || { echo "${v}는 숫자여야 한다" >&2; exit 2; }
done

log() { printf '%s %s\n' "$(date '+%F %T')" "$*"; }
die() { log "멈춤: $*" >&2; exit 1; }
DC() { docker compose "$@"; }

[ -f .env ] || die ".env가 없다 (노드 폴더 ~/fab/node에서 돈다)"
[ -f compose.yaml ] || die "compose.yaml이 없다 (노드 폴더에서 돈다)"
[ -x drain.sh ] || chmod +x drain.sh 2>/dev/null || true
# 287 §5: 4GB 노드인데 SERVER_MEM_LIMIT가 없으면 서버가 기본 1200m에 묶인다 — 멈추지 않고 경고만
memkb=$(sed -n 's/^MemTotal: *\([0-9]*\).*/\1/p' /proc/meminfo 2>/dev/null || true)
if [ "${memkb:-0}" -ge 3670016 ] && ! grep -q '^SERVER_MEM_LIMIT=' .env; then
  log "경고: 이 기계 메모리 $((memkb / 1024))MB인데 .env에 SERVER_MEM_LIMIT가 없다 — 서버가 1200m에 묶인다 (4GB 노드는 SERVER_MEM_LIMIT=3200m, README §9)" >&2
fi

# .env 값: raw = 등호 뒤 글자 그대로 (다시 쓸 때), val = 둘러싼 따옴표를 뗀 값 (psql에 줄 때)
raw() { { grep -E "^$1=" "${2:-.env}" || true; } | tail -1 | cut -d= -f2- | tr -d '\r'; }
val() {
  local v
  v=$(raw "$@")
  case "$v" in
    \"*\") v=${v#\"}; v=${v%\"} ;;
    \'*\') v=${v#\'}; v=${v%\'} ;;
  esac
  printf '%s' "$v"
}

# jdbc:postgresql://호스트[:포트]/DB[?sslmode=…&sslrootcert=…] → U_HOST U_PORT U_DB U_SSLMODE U_ROOTCERT U_LIBPQ
parse_url() {
  local u=$1 re='^jdbc:postgresql://([A-Za-z0-9.-]+)(:([0-9]+))?/([A-Za-z0-9_]+)(\?(.*))?$' q p
  U_HOST="" U_PORT="" U_DB="" U_SSLMODE="" U_ROOTCERT="" U_LIBPQ=""
  [[ "$u" =~ $re ]] || return 1
  U_HOST=${BASH_REMATCH[1]}
  U_PORT=${BASH_REMATCH[3]:-5432}
  U_DB=${BASH_REMATCH[4]}
  q=${BASH_REMATCH[6]}
  while [ -n "$q" ]; do
    p=${q%%&*}
    [ "$p" = "$q" ] && q="" || q=${q#*&}
    case "${p%%=*}" in
      sslmode) U_SSLMODE=${p#*=} ;;
      sslrootcert) U_ROOTCERT=${p#*=} ;;
      "") ;;
      *) return 2 ;;
    esac
  done
  U_LIBPQ="postgresql://$U_HOST:$U_PORT/$U_DB"
  [ -n "$U_SSLMODE" ] && U_LIBPQ+="?sslmode=$U_SSLMODE"
  [ -n "$U_ROOTCERT" ] && U_LIBPQ+="&sslrootcert=$U_ROOTCERT"
  return 0
}

server_running() { [ -n "$(DC ps -q --status running server 2>/dev/null || true)" ]; }

# 옛 DB(컨테이너) 질의: SQL은 표준 입력으로 (컨테이너 안 소켓, 비밀번호 필요 없음)
src_sql() { DC exec -T db sh -c 'psql -X -At -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$1"' src "$SRC_DB" <<< "$1"; }

# 새 DB 질의: 일회용 postgres 컨테이너의 psql (PG_CLIENT_IMAGE). 비밀번호는 PGPASSWORD 환경 변수 이름만 넘긴다.
# secrets/를 서버와 같은 /run/secrets로 붙인다 — verify-full의 sslrootcert 경로가 서버와 같게
# 305 §4-2: 기본 클라이언트 이미지는 digest 고정 (backup_lib.sh와 같게)
PG_IMAGE="${PG_CLIENT_IMAGE:-postgres:17-alpine@sha256:b0f9560a2de083e2cc7382e75f808c7381a32852a7ec49117deedb300e552b24}" NET="${PG_NET:-bridge}"
pgc() {
  local args=(--rm --network "$NET" -e PGPASSWORD -e PGCONNECT_TIMEOUT=10)
  [ -d secrets ] && args+=(-v "$HERE/secrets:/run/secrets:ro")
  docker run "${args[@]}" "$PG_IMAGE" "$@" < /dev/null
}
new_sql() { pgc psql -X -At -v ON_ERROR_STOP=1 -U "$NEW_USER" -d "$NEW_LIBPQ" -c "$1"; }

JDBC_SQL="SELECT count(*) FROM pg_stat_activity WHERE usename = current_user AND application_name = 'PostgreSQL JDBC Driver' AND pid <> pg_backend_pid()"
TABLES_SQL="SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'"
# 서버가 켜질 때 만드는 표 (JdbcAccountStore·JdbcClusterStore·PlayEventStore·AdViewStore — CREATE TABLE IF NOT EXISTS)
MAIN_TABLES="accounts profiles purchases mails match_audits match_queue cluster_nodes play_events ad_views"

# 드레인 (rollout.sh와 같은 셈: matches·open_results·rooms가 0, DRAIN_GRACE 뒤 다시 보고도 0)
admin() { ./drain.sh "$1"; }
num() { printf '%s' "$2" | sed -n 's/.*"'"$1"'":\([0-9]*\).*/\1/p'; }
quiet() { [ "$(num matches "$1")" = 0 ] && [ "$(num open_results "$1")" = 0 ] && [ "$(num rooms "$1")" = 0 ]; }
drain_and_wait() {
  local s start miss=0 el
  if [ -n "$NO_DRAIN" ]; then log "드레인 없이 (--no-drain): 진행 중인 판은 잃는다"; return 0; fi
  server_running || { log "서버가 꺼져 있다 — 드레인 없이"; return 0; }
  s=$(admin POST) || die "드레인을 시작하지 못했다 (ADMIN_TOKEN 확인. 드레인이 없는 옛 서버면 --no-drain)"
  DRAINED=1
  log "드레인 시작 $s"
  start=$(date +%s)
  while :; do
    s=$(admin GET 2>/dev/null) || s=""
    if [ -z "$s" ]; then
      miss=$((miss + 1))
      [ $miss -ge 3 ] && { log "서버가 답하지 않는다 — 기다리지 않는다"; break; }
    else
      miss=0
      if quiet "$s"; then
        sleep "$DRAIN_GRACE"
        s=$(admin GET 2>/dev/null) || s=""
        if [ -z "$s" ] || quiet "$s"; then log "판·방 없음 $s"; break; fi
      fi
    fi
    el=$(( $(date +%s) - start ))
    [ "$el" -ge "$DRAIN_TIMEOUT" ] && { log "${DRAIN_TIMEOUT}초 지남 — 남은 판을 두고 넘어간다 $s"; break; }
    [ $(( el % 60 )) -lt 10 ] && log "기다림 ${el}초 $s"
    sleep 10
  done
}

wait_ready() {
  local start
  start=$(date +%s)
  until [ "$(DC exec -T server curl -fs http://127.0.0.1:8080/readyz 2>/dev/null)" = ready ]; do
    [ $(( $(date +%s) - start )) -ge "$READY_TIMEOUT" ] && return 1
    sleep 3
  done
  log "서버 준비됨 ($(( $(date +%s) - start ))초)"
}

# 서버가 이 DB에 붙었나 (JDBC 연결이 보일 때까지 최대 30초)
wait_jdbc() {  # new | src
  local n=0
  for _ in $(seq 1 10); do
    if [ "$1" = new ]; then n=$(new_sql "$JDBC_SQL" 2>/dev/null || echo 0); else n=$(src_sql "$JDBC_SQL" 2>/dev/null || echo 0); fi
    [ "${n:-0}" -gt 0 ] 2>/dev/null && { log "서버 연결 ${n}개가 $( [ "$1" = new ] && echo 새 || echo 옛 ) DB에 보인다"; return 0; }
    sleep 3
  done
  return 1
}

check_domain() {
  [ -n "${DOMAIN:-}" ] || return 0
  local got
  got=$(curl -fs --max-time 10 "https://$DOMAIN/healthz" || true)
  [ "$got" = ok ] && log "https://$DOMAIN/healthz ok" || log "경고: https://$DOMAIN/healthz가 ok가 아니다 ($got) — 게이트웨이를 본다"
}

confirm() {  # 낱말
  [ -n "$YES" ] && return 0
  [ -r /dev/tty ] || die "확인할 터미널이 없다 (--yes로)"
  local ans
  printf "계속하려면 '%s'를 친다: " "$1" > /dev/tty
  read -r ans < /dev/tty
  [ "$ans" = "$1" ] || die "그만둠"
}

# 실패·중단 때 (EXIT 덫): .env를 바꾼 뒤면 옛 DB로 되돌리고, 드레인만 했으면 드레인을 푼다
STAGE="" DRAINED="" TS=$(date +%Y%m%d-%H%M%S) ENV_BAK=""
cleanup() {
  local rc=$?
  trap - EXIT INT TERM HUP
  if [ "$rc" != 0 ]; then
    if [ "$STAGE" = switched ]; then
      log "되돌림: .env를 바꾸기 전으로, 서버를 옛 DB로 다시 켠다" >&2
      cp -p "$ENV_BAK" .env
      DC up -d --force-recreate server >/dev/null 2>&1 || true
      wait_ready || log "옛 DB로도 준비되지 않았다 — docker compose logs server를 본다" >&2
    elif [ -n "$DRAINED" ]; then
      admin DELETE >/dev/null 2>&1 && log "드레인을 풀었다" >&2 || log "드레인을 풀지 못했다 — ./drain.sh DELETE" >&2
    fi
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# ---------- 검사 (run·check) ----------
preflight() {
  local cur prof tables sv ssl err rc=0
  cur=$(val DB_URL)
  parse_url "$cur" || die "지금 DB_URL 모양이 틀림"
  [ "$U_HOST" = db ] || die "지금 DB_URL의 호스트가 db(컨테이너)가 아니다 ($U_HOST) — 이미 바꿨나? 되돌리려면 rollback"
  prof=$(val COMPOSE_PROFILES)
  [ -z "$prof" ] || [ "$prof" = local-db ] || die "COMPOSE_PROFILES에 local-db 말고 다른 값이 있다 ($prof) — 손으로 정리한 뒤"

  NEW_URL_RAW=$(raw NEW_DB_URL); NEW_USER_RAW=$(raw NEW_DB_USER); NEW_PW_RAW=$(raw NEW_DB_PASSWORD)
  NEW_URL=$(val NEW_DB_URL); NEW_USER=$(val NEW_DB_USER)
  [ -n "$NEW_URL" ] && [ -n "$NEW_USER" ] && [ -n "$(val NEW_DB_PASSWORD)" ] \
    || die ".env에 NEW_DB_URL·NEW_DB_USER·NEW_DB_PASSWORD 세 줄이 필요하다 (README §8)"
  [[ "$NEW_USER" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "NEW_DB_USER 모양이 틀림"
  case "$(val NEW_DB_PASSWORD)" in *'$'*) die 'NEW_DB_PASSWORD에 $가 있다 — compose가 바꿔 읽는다. openssl rand -hex 20 같은 값으로';; esac
  parse_url "$NEW_URL" || rc=$?
  [ $rc = 0 ] || die "NEW_DB_URL 모양이 틀림 (jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require, 물음표 뒤는 sslmode·sslrootcert만)"
  NEW_HOST=$U_HOST NEW_PORT=$U_PORT NEW_DB=$U_DB NEW_SSLMODE=$U_SSLMODE NEW_LIBPQ=$U_LIBPQ
  case "$NEW_SSLMODE" in
    require|verify-ca|verify-full) ;;
    *) die "NEW_DB_URL에 sslmode=require(또는 verify-ca·verify-full)가 필요하다 (지금: ${NEW_SSLMODE:-없음})" ;;
  esac
  if [ -n "$U_ROOTCERT" ]; then
    [[ "$U_ROOTCERT" =~ ^/run/secrets/[A-Za-z0-9._-]+$ ]] || die "sslrootcert는 /run/secrets/<파일> (노드 secrets/ 폴더)"
    [ -f "secrets/${U_ROOTCERT#/run/secrets/}" ] || die "secrets/${U_ROOTCERT#/run/secrets/}가 없다"
  fi
  [ "$NEW_HOST" != db ] || die "NEW_DB_URL의 호스트가 db(옛 컨테이너)다"
  export PGPASSWORD
  PGPASSWORD=$(val NEW_DB_PASSWORD)

  log "지금: 컨테이너 db / $U_DB (데이터는 옮기지 않는다 — 새 DB는 빈 채로 시작)"
  log "새 DB: $NEW_HOST:$NEW_PORT / $NEW_DB, 사용자 $NEW_USER, sslmode=$NEW_SSLMODE${U_ROOTCERT:+, 인증서 $U_ROOTCERT}, 비밀번호 설정됨"
  err=$(mktemp)
  ssl=$(new_sql "SELECT ssl::text || ' ' || coalesce(version, '') FROM pg_stat_ssl WHERE pid = pg_backend_pid()" 2>"$err") \
    || { sed 's/^/  /' "$err" >&2; rm -f "$err"; die "새 DB에 붙지 못했다 (엔드포인트·사용자·비밀번호·공개 모드·같은 리전인지)"; }
  rm -f "$err"
  [ "${ssl%% *}" = true ] || die "새 DB 연결이 TLS가 아니다 ($ssl)"
  log "새 DB 연결 TLS 확인 (${ssl#* })"
  sv=$(new_sql "SHOW server_version_num")
  log "새 DB PostgreSQL $((sv / 10000)) ($sv)"
  [ $((sv / 10000)) -ge 15 ] || die "새 DB가 PostgreSQL $((sv / 10000)) — 15 이상으로 만든다"
  # 서버가 표를 만들 수 있나: public에 표를 만들 권한 (빈 DB에서도 켜질 수 있게)
  [ "$(new_sql "SELECT has_schema_privilege(current_user, 'public', 'CREATE')")" = t ] \
    || die "새 DB의 public 스키마에 $NEW_USER가 표를 만들 수 없다 (마스터 사용자·마스터 DB 이름 확인)"
  log "새 DB public 스키마에 표 만들기 권한 있음"
  tables=$(new_sql "$TABLES_SQL")
  if [ "$tables" = 0 ]; then log "새 DB는 비어 있다 — 서버가 켜질 때 표를 만든다"
  else log "새 DB에 표가 이미 ${tables}개 있다 (전에 서버가 붙었던 것) — 그대로 쓴다 (CREATE TABLE IF NOT EXISTS)"; fi
}

table_counts() {
  local t out=""
  for t in $MAIN_TABLES; do out+="$t=$(new_sql "SELECT count(*) FROM public.$t" 2>/dev/null || echo '?') "; done
  log "  $out"
}

# ---------- run ----------
do_run() {
  preflight
  if [ -n "$DRY" ]; then
    log "검사 끝 — 바꾼 것 없음. 바꾸려면: ./switch_db.sh run"
    return 0
  fi
  log "새 판을 받지 않고(드레인) 판이 끝나길 기다린 뒤 서버를 새 DB로 다시 만든다. 기기는 새 DB에서 새 게스트가 된다 (데이터를 옮기지 않음)"
  confirm switch

  drain_and_wait
  ENV_BAK=".env.before-switch-$TS"
  cp -p .env "$ENV_BAK"
  chmod 600 "$ENV_BAK"
  STAGE=switched
  ( umask 077
    { grep -vE '^(COMPOSE_PROFILES|DB_URL|DB_USER|DB_PASSWORD|NEW_DB_URL|NEW_DB_USER|NEW_DB_PASSWORD)=' .env || true
      printf '# 관리형 PostgreSQL (276, %s에 switch_db.sh가 바꿈 — 전: %s)\n' "$TS" "$ENV_BAK"
      printf 'DB_URL=%s\nDB_USER=%s\nDB_PASSWORD=%s\n' "$NEW_URL_RAW" "$NEW_USER_RAW" "$NEW_PW_RAW"
    } > .env.new )
  cat .env.new > .env && rm -f .env.new
  log ".env 바꿈 (COMPOSE_PROFILES 지움, DB_* = 새 DB, 전 것은 $ENV_BAK)"

  DC up -d --force-recreate server >/dev/null
  wait_ready || { DC logs --tail 40 server >&2 || true; die "새 DB로 ${READY_TIMEOUT}초 안에 준비되지 않았다"; }
  wait_jdbc new || die "새 DB에 서버 연결이 보이지 않는다"
  local tables
  [ "$(new_sql "SELECT to_regclass('public.accounts') IS NOT NULL AND to_regclass('public.profiles') IS NOT NULL")" = t ] \
    || die "서버가 표(accounts·profiles)를 만들지 않았다"
  tables=$(new_sql "$TABLES_SQL")
  log "새 DB 표 ${tables}개 (서버가 만듦):"
  table_counts
  STAGE=finished
  DRAINED=""
  check_domain

  cat <<EOT

== 바꿈 끝 ($(date '+%F %T'))
- 서버는 새 DB(빈 DB에서 시작)를 쓴다. db 컨테이너와 볼륨은 그대로 있다 (서버는 더 쓰지 않는다).
- 문제가 보이면 곧바로: ./switch_db.sh rollback   (바꾼 뒤 새 DB에 쓰인 것은 옛 DB에 없다)
- 백업: backup.sh가 이제 새 DB를 덤프한다 (cron 그대로). 한 번 손으로 ./backup.sh.
- 옛 DB 볼륨은 바로 지우지 않는다 — 한동안 두었다가 README §8-5로 치운다.
EOT
}

# ---------- rollback ----------
do_rollback() {
  local bak cur
  bak=$(ls -1t .env.before-switch-* 2>/dev/null | head -1 || true)
  [ -n "$bak" ] || die ".env.before-switch-*가 없다 (바꾼 적 없음)"
  parse_url "$(val DB_URL "$bak")" && [ "$U_HOST" = db ] || die "$bak의 DB_URL이 컨테이너 DB가 아니다"
  SRC_DB=$U_DB
  cur=$(val DB_URL)
  parse_url "$cur" || die "지금 DB_URL 모양이 틀림"
  [ "$U_HOST" != db ] || die "지금 이미 컨테이너 DB를 쓴다"
  log "되돌리기: $bak 로 (옛 컨테이너 DB / $SRC_DB). 지금 .env는 .env.after-switch-$TS 로 둔다"
  log "주의: 바꾼 뒤 새 DB($U_HOST)에 쓰인 계정·보상·결제는 옛 DB에 없다"
  confirm rollback

  drain_and_wait
  cp -p .env ".env.after-switch-$TS"
  chmod 600 ".env.after-switch-$TS"
  cat "$bak" > .env
  log ".env 되살림"
  DC up -d db >/dev/null
  for _ in $(seq 1 30); do DC exec -T db sh -c 'pg_isready -U "$POSTGRES_USER" -d "$1"' src "$SRC_DB" >/dev/null 2>&1 && break; sleep 2; done
  DC up -d --force-recreate server >/dev/null
  wait_ready || { DC logs --tail 40 server >&2 || true; die "옛 DB로 준비되지 않았다 — 지금 .env를 .env.after-switch-$TS 로 돌려 다시 볼 수 있다"; }
  DRAINED=""
  wait_jdbc src || die "옛 DB에 서버 연결이 보이지 않는다"
  check_domain
  log "되돌리기 끝 — 서버는 옛 컨테이너 DB를 쓴다"
}

case "$CMD" in
  run) do_run ;;
  rollback) do_rollback ;;
esac
