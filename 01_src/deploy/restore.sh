#!/usr/bin/env bash
# 백업 되살리기 (구현사항 305 §2-4). 노드 폴더(~/fab/node)에서도, 맥(01_src/deploy)에서도.
#   restore.sh list                                     (노드) 버킷의 백업 목록
#   restore.sh fetch <객체 이름|latest|latest-weekly>   (노드) 버킷에서 받아 표준 출력으로 (암호문 그대로)
#   restore.sh restore <파일|-> [--identity <키 파일>] [--target scratch|container|postgresql://…] [--keep] [--yes]
# restore:
#   .age(암호문)는 개인키로 푼다: --identity, AGE_IDENTITY_FILE, 기본 ~/.config/fabfab/backup.key. .dump(평문 로컬 백업)는 그대로.
#   --target scratch (기본)  일회용 PostgreSQL 컨테이너(포트 없음)에 되살려 표마다 줄 수를 보이고 지운다 (--keep이면 남김). 운영 DB를 건드리지 않는다
#   --target container       이 노드 db 컨테이너에 덮어씀 (--clean). 서버를 먼저 멈춘다 (README §7-1)
#   --target postgresql://…  다른 DB (관리형 새 DB 등). 사용자·비밀번호는 PGUSER·PGPASSWORD 환경 변수. 같은 리전 노드에서 (관리형은 공개 모드 끔)
# 보통 순서 (개인키는 노드로 보내지 않는다):
#   ssh -F ~/.ssh/fab_config fab-n1 'cd ~/fab/node && ./restore.sh fetch latest' > /tmp/x.age
#   01_src/deploy/restore.sh restore /tmp/x.age            # 맥에서 풀어 scratch로 확인
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE"
umask 077
# shellcheck source=backup_lib.sh
. ./backup_lib.sh
PG_IMAGE="${PG_CLIENT_IMAGE:-$BK_PG_IMAGE_DEFAULT}"
CF=compose.prod.yaml
[ -f "$CF" ] || CF=compose.yaml

usage() { sed -n '2,5p' "$0" >&2; exit 2; }
die() { echo "실패: $*" >&2; exit 1; }

cmd_list() {
  bk_s3_load || die "버킷 설정이 없다 (backup.env의 BACKUP_S3_*)"
  bk_aws - s3 ls --recursive --human-readable "s3://$BK_BUCKET/$BK_PREFIX" < /dev/null
}

cmd_fetch() {
  local key=${1:-}
  [ -n "$key" ] || usage
  bk_s3_load || die "버킷 설정이 없다 (backup.env의 BACKUP_S3_*)"
  case "$key" in
    latest) key=$(bk_list daily/ | tail -1) ;;
    latest-weekly) key=$(bk_list weekly/ | tail -1) ;;
    "$BK_PREFIX"*) ;;
    *) key="$BK_PREFIX$key" ;;
  esac
  [ -n "$key" ] || die "버킷에 백업이 없다"
  [[ "$key" =~ ^[A-Za-z0-9._/-]+$ ]] || die "객체 이름 모양이 틀림"
  echo "받음: s3://$BK_BUCKET/$key" >&2
  bk_aws - s3 cp --only-show-errors "s3://$BK_BUCKET/$key" - < /dev/null
}

cmd_restore() {
  local src="" identity="${AGE_IDENTITY_FILE:-$HOME/.config/fabfab/backup.key}" target=scratch keep="" yes=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --identity) identity=${2:-}; shift 2 ;;
      --target) target=${2:-}; shift 2 ;;
      --keep) keep=1; shift ;;
      --yes) yes=1; shift ;;
      -h|--help) usage ;;
      *) [ -z "$src" ] || usage; src=$1; shift ;;
    esac
  done
  [ -n "$src" ] || usage
  WORK=$(mktemp -d)
  trap 'rm -rf "$WORK"' EXIT
  local in="$WORK/in" dump="$WORK/db.dump"
  if [ "$src" = - ]; then cat > "$in"; else [ -f "$src" ] || die "파일이 없다: $src"; cp "$src" "$in"; fi
  local head
  head=$(head -c 21 "$in" | LC_ALL=C tr -d '\0')
  if [ "$head" = "age-encryption.org/v1" ]; then
    [ -f "$identity" ] || die "개인키가 없다: $identity (--identity)"
    bk_warn_perm "$identity"
    local age_bin
    age_bin=$(bk_age) || die "age를 준비하지 못했다"
    "$age_bin" -d -i "$identity" -o "$dump" "$in" || die "풀지 못했다 (다른 키이거나 바뀐 파일)"
    echo "풀었다: $(du -h "$dump" | cut -f1)" >&2
  elif [ "${head:0:5}" = PGDMP ]; then
    mv "$in" "$dump"
  else
    die "age 암호문도 pg_dump custom 형식도 아니다"
  fi
  docker run --rm -i "$PG_IMAGE" pg_restore -l < "$dump" | grep -q 'TABLE DATA public accounts ' \
    || die "덤프 목차에 accounts 표 데이터가 없다"

  case "$target" in
    scratch) restore_scratch "$dump" "$keep" ;;
    container) restore_container "$dump" "$yes" ;;
    postgresql://*) restore_url "$dump" "$target" "$yes" ;;
    *) die "--target은 scratch | container | postgresql://…" ;;
  esac
}

# 표마다 줄 수 (public 스키마)
COUNT_SQL="SELECT format('SELECT %L AS t, count(*) FROM %I', tablename, tablename) FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename
\\gexec"

restore_scratch() {
  local dump=$1 keep=$2 name pw
  name="fab-restore-$(date +%Y%m%d%H%M%S)-$$"
  pw=$(openssl rand -hex 16)
  # 포트를 열지 않는다 (docker exec로만). 비밀번호는 컨테이너 안에서만 쓰는 일회용
  docker run -d --name "$name" --network none -e POSTGRES_PASSWORD="$pw" -e POSTGRES_DB=fabdefense "$PG_IMAGE" > /dev/null
  [ -n "$keep" ] || trap 'docker rm -f "'"$name"'" > /dev/null 2>&1; rm -rf "$WORK"' EXIT
  local i
  for i in $(seq 1 60); do
    # TCP(127.0.0.1)로 본다: 초기화 중의 임시 서버는 유닉스 소켓만 열어 여기서 걸러진다
    docker exec "$name" pg_isready -h 127.0.0.1 -U postgres -d fabdefense -q 2>/dev/null && break
    [ "$i" = 60 ] && die "scratch PostgreSQL이 켜지지 않았다"
    sleep 1
  done
  docker exec -i "$name" pg_restore -U postgres -d fabdefense --no-owner --no-acl --exit-on-error < "$dump" \
    || die "pg_restore 실패"
  echo "== scratch 되살림 ($name) — 표마다 줄 수"
  printf '%s\n' "$COUNT_SQL" | docker exec -i "$name" psql -X -q -At -U postgres -d fabdefense -F ' ' | sed 's/^/  /'
  if [ -n "$keep" ]; then
    echo "남겨 둠: docker exec -it $name psql -U postgres -d fabdefense   (치우기: docker rm -f $name)"
  fi
}

restore_container() {
  local dump=$1 yes=$2
  [ -f "$CF" ] || die "노드 폴더에서 돌린다 ($CF 없음)"
  [ -n "$(docker compose -f "$CF" ps -q db 2>/dev/null)" ] || die "db 컨테이너가 없다"
  if [ -n "$(docker compose -f "$CF" ps -q --status running server 2>/dev/null)" ]; then
    die "서버가 돌고 있다 — ./drain.sh POST → 판 0 → docker compose stop server 뒤에 (README §7-1)"
  fi
  if [ -z "$yes" ]; then
    printf "이 노드 db 컨테이너의 fabdefense를 덮어쓴다. 'restore'를 친다: " >&2
    local a; read -r a; [ "$a" = restore ] || die "그만둠"
  fi
  docker compose -f "$CF" exec -T db sh -c 'pg_restore -U "$POSTGRES_USER" -d fabdefense --clean --if-exists --no-owner --no-acl' < "$dump" \
    || die "pg_restore 실패"
  echo "되살림 (컨테이너) — 표마다 줄 수:"
  printf '%s\n' "$COUNT_SQL" | docker compose -f "$CF" exec -T db sh -c 'psql -X -q -At -U "$POSTGRES_USER" -d fabdefense -F " "' | sed 's/^/  /'
  echo "다음: docker compose up -d server"
}

restore_url() {
  local dump=$1 url=$2 yes=$3
  [[ "$url" =~ ^postgresql://[A-Za-z0-9.-]+(:[0-9]+)?/[A-Za-z0-9_]+(\?[A-Za-z0-9=_\&./-]*)?$ ]] \
    || die "주소 모양: postgresql://<호스트>:5432/<DB>?sslmode=require (사용자·비밀번호는 PGUSER·PGPASSWORD)"
  [ -n "${PGUSER:-}" ] && [ -n "${PGPASSWORD:-}" ] || die "PGUSER·PGPASSWORD 환경 변수가 필요하다"
  if [ -z "$yes" ]; then
    printf "%s 에 되살린다 (빈 DB여야 한다). 'restore'를 친다: " "${url%%\?*}" >&2
    local a; read -r a; [ "$a" = restore ] || die "그만둠"
  fi
  local args=(--rm -i --network "${PG_NET:-bridge}" -e PGUSER -e PGPASSWORD -e PGCONNECT_TIMEOUT=10)
  [ -d secrets ] && args+=(-v "$HERE/secrets:/run/secrets:ro")
  docker run "${args[@]}" "$PG_IMAGE" pg_restore --no-owner --no-acl --exit-on-error -d "$url" < "$dump" || die "pg_restore 실패"
  echo "되살림 (${url%%\?*}) — 표마다 줄 수:"
  printf '%s\n' "$COUNT_SQL" | docker run "${args[@]}" "$PG_IMAGE" psql -X -q -At -F ' ' -d "$url" | sed 's/^/  /'
}

case "${1:-}" in
  list) shift; cmd_list "$@" ;;
  fetch) shift; cmd_fetch "$@" ;;
  restore) shift; cmd_restore "$@" ;;
  *) usage ;;
esac
