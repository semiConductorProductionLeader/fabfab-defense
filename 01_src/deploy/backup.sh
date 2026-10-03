#!/usr/bin/env bash
# 운영 DB 백업 (구현사항 238 §6, 248 §10, 276 §4). 한 대 VM(compose.prod.yaml) 또는 노드 폴더(~/fab/node, compose.yaml)에서 하루 한 번 (cron):
#   15 4 * * * cd /home/ubuntu/fab/node && ./backup.sh >> backups/backup.log 2>&1
# 어느 DB인지는 .env의 DB_URL로 고른다: 호스트가 db면 이 기계의 db 컨테이너, 아니면 관리형 PostgreSQL.
#  (관리형으로 옮긴 뒤에도 db 컨테이너가 되돌리기용으로 살아 있을 수 있다 — 컨테이너가 있는지로 고르면 옛 DB를 백업한다)
# 관리형도 덤프한다: Lightsail 자동 백업(7일)은 DB를 지우면 같이 지워진다. 노드가 여럿이면 한 노드의 cron만.
#   관리형은 일회용 컨테이너(PG_CLIENT_IMAGE, 기본 postgres:17-alpine)의 pg_dump. 비밀번호는 PGPASSWORD 환경 변수로만.
#   PG_NET: 그 컨테이너의 도커 네트워크 (기본 bridge)
# 되살리기 (컨테이너): docker compose -f <compose 파일> exec -T db pg_restore -U fab -d fabdefense --clean < backups/<파일>.dump
# 되살리기 (관리형): README §8-5 (콘솔의 시점 복구, 또는 빈 DB에 pg_restore --no-owner)
set -euo pipefail
cd "$(dirname "$0")"
KEEP="${KEEP:-14}"
CF=compose.prod.yaml
[ -f "$CF" ] || CF=compose.yaml
ts() { date '+%F %T'; }
raw() { { grep -E "^$1=" .env 2>/dev/null || true; } | tail -1 | cut -d= -f2- | tr -d '\r'; }
val() {
  local v
  v=$(raw "$1")
  case "$v" in
    \"*\") v=${v#\"}; v=${v%\"} ;;
    \'*\') v=${v#\'}; v=${v%\'} ;;
  esac
  printf '%s' "$v"
}
url=$(val DB_URL)
re='^jdbc:postgresql://([A-Za-z0-9.-]+)(:([0-9]+))?/([A-Za-z0-9_]+)(\?(.*))?$'
mkdir -p backups
out="backups/fab-$(date +%Y%m%d-%H%M).dump"
trap 'rm -f "$out.part"' EXIT

if [ -z "$url" ] || { [[ "$url" =~ $re ]] && [ "${BASH_REMATCH[1]}" = db ]; }; then
  # 이 기계의 db 컨테이너 (DB_URL이 없는 238 한 대 구성도 여기)
  if [ -z "$(docker compose -f "$CF" ps -q db 2>/dev/null)" ]; then
    echo "$(ts) 실패: DB_URL이 db 컨테이너인데 db 컨테이너가 없다" >&2
    exit 1
  fi
  docker compose -f "$CF" exec -T db sh -c 'pg_dump -U "$POSTGRES_USER" -d fabdefense -Fc' > "$out.part"
  kind="컨테이너"
else
  [[ "$url" =~ $re ]] || { echo "$(ts) 실패: DB_URL 모양이 틀림" >&2; exit 1; }
  host=${BASH_REMATCH[1]} port=${BASH_REMATCH[3]:-5432} db=${BASH_REMATCH[4]} q=${BASH_REMATCH[6]}
  libpq="postgresql://$host:$port/$db${q:+?$q}"
  user=$(val DB_USER)
  [[ "$user" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { echo "$(ts) 실패: DB_USER 모양이 틀림" >&2; exit 1; }
  export PGPASSWORD
  PGPASSWORD=$(val DB_PASSWORD)
  img="${PG_CLIENT_IMAGE:-postgres:17-alpine}"
  args=(--rm --network "${PG_NET:-bridge}" -e PGPASSWORD -e PGCONNECT_TIMEOUT=10)
  [ -d secrets ] && args+=(-v "$(pwd)/secrets:/run/secrets:ro")
  # pg_dump는 서버보다 낮은 메이저면 안 된다
  sv=$(docker run "${args[@]}" "$img" psql -X -At -U "$user" -d "$libpq" -c 'SHOW server_version_num' < /dev/null)
  cv=$(docker run "${args[@]}" "$img" pg_dump --version < /dev/null | awk '{print $NF}')
  if [ $((sv / 10000)) -gt "${cv%%.*}" ]; then
    echo "$(ts) 실패: 서버 PostgreSQL $((sv / 10000))이 pg_dump $cv보다 높다 — PG_CLIENT_IMAGE=postgres:$((sv / 10000))-alpine" >&2
    exit 1
  fi
  docker run "${args[@]}" "$img" pg_dump -U "$user" -d "$libpq" -Fc < /dev/null > "$out.part"
  kind="관리형 $host"
fi
mv "$out.part" "$out"
echo "$(ts) 백업 ($kind) $out ($(du -h "$out" | cut -f1))"
# 오래된 것부터 지운다 (migrate-*.dump는 남긴다)
ls -1t backups/fab-*.dump | tail -n +"$((KEEP + 1))" | xargs -r rm -f
