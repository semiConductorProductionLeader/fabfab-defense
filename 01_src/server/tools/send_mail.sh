#!/usr/bin/env bash
# 운영자 우편 (구현사항 179 §3). 서버가 도는 기계에서(SSH) 실행한다. 토큰은 환경 변수로만 받고 화면·명령줄에 드러내지 않는다.
#
#   ADMIN_TOKEN=... tools/send_mail.sh <우편.json>     보내기 (예: tools/mail_example.json)
#   ADMIN_TOKEN=... tools/send_mail.sh --list           최근 100통
#   ADMIN_TOKEN=... tools/send_mail.sh --delete m3      지우기
#
# 서버 주소는 SERVER (기본 http://127.0.0.1:8080). 서버도 같은 ADMIN_TOKEN으로 떠 있어야 한다.
set -euo pipefail

SERVER="${SERVER:-http://127.0.0.1:8080}"
if [ -z "${ADMIN_TOKEN:-}" ]; then
  echo "ADMIN_TOKEN 환경 변수가 없습니다" >&2
  exit 2
fi

# 헤더는 표준 입력으로 넘긴다 (ps에 토큰이 보이지 않게)
call() {
  printf 'X-Admin-Token: %s\n' "$ADMIN_TOKEN" | curl -sS -H @- -w '\nHTTP %{http_code}\n' "$@"
}

case "${1:-}" in
  --list)
    call "$SERVER/admin/mail"
    ;;
  --delete)
    [ -n "${2:-}" ] || { echo "지울 우편 id가 필요합니다 (예: m3)" >&2; exit 2; }
    call -X DELETE "$SERVER/admin/mail/$2"
    ;;
  ""|-h|--help)
    sed -n '2,9p' "$0"
    exit 2
    ;;
  *)
    [ -f "$1" ] || { echo "파일이 없습니다: $1" >&2; exit 2; }
    call -X POST -H 'Content-Type: application/json' --data-binary "@$1" "$SERVER/admin/mail"
    ;;
esac
