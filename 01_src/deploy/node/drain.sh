#!/bin/sh
# 노드 폴더에서 드레인 부르기 (구현사항 248 §4-5·§8-2): ./drain.sh POST|GET|DELETE
# 토큰은 컨테이너 안의 환경 변수 → printf(셸 내장)로 curl 설정(-K -)의 표준 입력에만 — ps의 명령줄에 나오지 않는다.
set -eu
case "${1:-}" in
  POST|GET|DELETE) ;;
  *) echo "usage: drain.sh POST|GET|DELETE" >&2; exit 2 ;;
esac
exec docker compose exec -T server sh -c \
  'printf "header = \"X-Admin-Token: %s\"\n" "$ADMIN_TOKEN" | curl -fsS -K - -X "$1" http://127.0.0.1:8080/admin/drain' \
  drain "$1"
