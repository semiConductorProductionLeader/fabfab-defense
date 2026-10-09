#!/bin/sh
# 노드 폴더에서 서버를 이 기계에 남아 있는 이전 이미지로 되돌린다 (README §7-3) — 배포가 잘못됐을 때 30초 안에.
#   ./rollback.sh            남아 있는 서버 이미지 목록 (최근 것부터, * = 지금 도는 것)
#   ./rollback.sh <번호>     그 이미지로 .env의 SERVER_IMAGE를 바꾸고 서버만 다시 만든다 → readyz 기다림
# 드레인은 하지 않는다 (지금 서버가 잘못됐을 때 쓰는 것이라 기다릴 판이 없다고 본다. 잃는 판이 있으면 그대로 잃는다).
# 되돌린 뒤 main도 고쳐야 한다 — 다음 배포가 다시 잘못된 이미지를 올린다. 바뀐 .env는 .env.before-rollback-<시각>에 남는다.
set -eu
cd "$(dirname "$0")"
[ -f .env ] || { echo ".env가 없다" >&2; exit 2; }
repo=$(grep -m1 '^SERVER_IMAGE=' .env | cut -d= -f2- | sed -E 's/[:@].*//')
[ -n "$repo" ] || { echo ".env에 SERVER_IMAGE가 없다" >&2; exit 2; }
now=$(docker inspect --format '{{.Image}}' "$(docker compose ps -q server 2>/dev/null)" 2>/dev/null || true)
list=$(docker images --digests --no-trunc --format '{{.ID}} {{.Digest}} {{.CreatedAt}}' "$repo" | grep -v '<none>' | sort -u -k1,1 | sort -rk3)
[ -n "$list" ] || { echo "남아 있는 $repo 이미지가 없다" >&2; exit 1; }
if [ -z "${1:-}" ]; then
  i=0
  echo "$list" | while read -r id digest created; do
    i=$((i + 1)); mark=" "; [ "$id" = "$now" ] && mark="*"
    echo "$mark $i  $(echo "$digest" | cut -c8-19)  $created"
  done
  echo "되돌리기: ./rollback.sh <번호>"
  exit 0
fi
case "$1" in *[!0-9]*|"") echo "번호를 준다" >&2; exit 2 ;; esac
line=$(echo "$list" | sed -n "${1}p")
[ -n "$line" ] || { echo "그런 번호가 없다" >&2; exit 2; }
id=$(echo "$line" | cut -d' ' -f1); digest=$(echo "$line" | cut -d' ' -f2)
[ "$id" = "$now" ] && { echo "지금 도는 이미지다 — 바꿀 것 없음"; exit 0; }
cp -p .env ".env.before-rollback-$(date +%Y%m%d-%H%M%S)"
tmp=$(mktemp ./.env.XXXXXX) && chmod 600 "$tmp"
sed -E "s#^SERVER_IMAGE=.*#SERVER_IMAGE=${repo}@${digest}#" .env > "$tmp" && mv "$tmp" .env
echo "SERVER_IMAGE → ${repo}@$(echo "$digest" | cut -c8-19)… 다시 만든다"
docker compose up -d --force-recreate server
start=$(date +%s)
until [ "$(docker compose exec -T server curl -fs http://127.0.0.1:8080/readyz 2>/dev/null)" = ready ]; do
  [ $(( $(date +%s) - start )) -ge 180 ] && { echo "180초 안에 준비되지 않았다" >&2; docker compose logs --tail 40 server >&2; exit 1; }
  sleep 3
done
echo "준비됨 ($(( $(date +%s) - start ))초). main을 고치고 다시 배포한다 — 안 그러면 다음 배포가 잘못된 이미지를 다시 올린다"
