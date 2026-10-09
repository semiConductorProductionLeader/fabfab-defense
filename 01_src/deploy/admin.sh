#!/usr/bin/env bash
# 운영자 페이지 열기 (구현사항 258 §6) — 맥에서:
#   01_src/deploy/admin.sh             운영 노드: SSH 터널 → 노드 관리 포트(127.0.0.1:8081) → 브라우저. Ctrl-C로 터널을 닫는다
#   LOCAL=1 01_src/deploy/admin.sh     맥에서 띄운 개발 서버 (ADMIN_TOKEN·ADMIN_PORT로 띄운 것)
# 환경 변수 (운영): SSH_CONFIG(기본 ~/.ssh/fab_config), ADMIN_HOST(기본 fab-n2 — 그 설정의 Host 이름),
#   NODE_DIR(기본 fab/node, 홈 기준), REMOTE_PORT(노드 관리 포트, 기본 8081), LOCAL_PORT(맥 쪽, 기본 9080)
# 환경 변수 (로컬): ADMIN_PORT(기본 8081), ADMIN_TOKEN(없으면 01_src/server/.env의 ADMIN_TOKEN= 줄)
# 토큰은 셸 변수에만 둔다 — 화면·파일에 쓰지 않는다. 브라우저에는 주소 조각(#t=)으로 넘기고, 페이지가 곧바로 주소에서 지운다.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# 305 §5: 이 맥의 비밀 파일이 남에게 읽히면 경고만 (값은 읽지 않는다)
# shellcheck source=backup_lib.sh
. "$HERE/backup_lib.sh"
bk_warn_perm "$HOME/.ssh/fab_deploy" "$HOME/.config/fabfab/backup.key" "$HERE/../server/.env"

# 주소 조각에 넣을 수 있게 (영문·숫자·-._~ 밖은 %XX)
urlencode() {
  # 바이트 단위로 (UTF-8 여러 바이트 글자도 %XX씩)
  local LC_ALL=C
  local s=$1 out="" c i
  for ((i = 0; i < ${#s}; i++)); do
    c=${s:i:1}
    case "$c" in
      [A-Za-z0-9._~-]) out+=$c ;;
      *) out+=$(printf '%%%02X' "'$c") ;;
    esac
  done
  printf '%s' "$out"
}

# 따옴표·CR 벗기기 (.env 값)
clean() {
  local v=${1%$'\r'}
  v=${v#\"}; v=${v%\"}; v=${v#\'}; v=${v%\'}
  printf '%s' "$v"
}

open_page() {
  local base=$1 tok=$2
  command -v open >/dev/null || { echo "open 명령이 없다 (맥에서 돌린다)" >&2; return 1; }
  open "$base#t=$(urlencode "$tok")"
}

# 페이지가 200이고 운영자 페이지일 때까지, 최대 15초 (토큰 없이 — 페이지에는 비밀이 없다).
# 터널 pid가 있으면 200을 받은 뒤에도 터널이 살아 있어야 한다 (다른 것이 답한 페이지에 토큰을 넘기지 않게)
wait_page() {
  local url=$1 pid=${2:-} code="" body end=$((SECONDS + 15))
  while [ "$SECONDS" -lt "$end" ]; do
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
      echo "SSH 터널이 끝났다 (SSH 접속 실패 또는 맥 쪽 포트가 쓰이는 중)" >&2
      return 1
    fi
    body=$(curl -s --max-time 1 -w '\n%{http_code}' "$url" || true)
    code=${body##*$'\n'}
    if [ "$code" = 200 ]; then
      if [[ "$body" != *"팹팹 디펜스 운영자"* ]]; then
        echo "$url 이 운영자 페이지가 아니다 — 다른 프로그램이 그 포트를 쓰는 중" >&2
        return 1
      fi
      if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
        echo "SSH 터널이 끝났다" >&2
        return 1
      fi
      return 0
    fi
    if [ "$code" = 404 ]; then
      echo "관리 페이지가 없다 (404) — 서버가 관리 포트를 열지 않았다: 새 이미지·compose로 배포했나, ADMIN_PORT·ADMIN_TOKEN이 있나" >&2
      return 1
    fi
    sleep 0.5
  done
  echo "관리 페이지가 답하지 않는다 ($url, 마지막 답 ${code:-없음})" >&2
  return 1
}

if [ "${LOCAL:-}" = 1 ]; then
  port=${ADMIN_PORT:-8081}
  token=${ADMIN_TOKEN:-}
  envf="$HERE/../server/.env"
  if [ -z "$token" ] && [ -f "$envf" ]; then
    token=$(clean "$(grep -m1 '^ADMIN_TOKEN=' "$envf" | cut -d= -f2- || true)")
  fi
  [ -n "$token" ] || { echo "ADMIN_TOKEN이 없다 (환경 변수 또는 01_src/server/.env)" >&2; exit 2; }
  # 305 §6: 32자보다 짧으면 서버가 관리 포트를 열지 않는다 (길이만 본다)
  [ "${#token}" -ge 32 ] || echo "경고: ADMIN_TOKEN이 ${#token}자 — 32자 이상이어야 서버가 관리 포트를 연다 (openssl rand -hex 24)" >&2
  base="http://127.0.0.1:$port/admin/"
  wait_page "$base"
  open_page "$base" "$token"
  echo "열었다: $base"
  exit 0
fi

SSH_CONFIG=${SSH_CONFIG:-$HOME/.ssh/fab_config}
ADMIN_HOST=${ADMIN_HOST:-fab-n2}
NODE_DIR=${NODE_DIR:-fab/node}
REMOTE_PORT=${REMOTE_PORT:-8081}
LOCAL_PORT=${LOCAL_PORT:-9080}
[ -f "$SSH_CONFIG" ] || { echo "SSH 설정 파일이 없다: $SSH_CONFIG (SSH_CONFIG로 바꾼다)" >&2; exit 2; }
[[ "$ADMIN_HOST" =~ ^[A-Za-z0-9._-]+$ && "$NODE_DIR" =~ ^[A-Za-z0-9._/-]+$ ]] || { echo "ADMIN_HOST·NODE_DIR 모양이 틀림" >&2; exit 2; }
[[ "$REMOTE_PORT" =~ ^[0-9]+$ && "$LOCAL_PORT" =~ ^[0-9]+$ ]] || { echo "포트는 숫자" >&2; exit 2; }

TUNNEL_PID=""
cleanup() {
  if [ -n "$TUNNEL_PID" ]; then
    kill "$TUNNEL_PID" 2>/dev/null || true
    wait "$TUNNEL_PID" 2>/dev/null || true
    echo "터널을 닫았다"
  fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# 1) 맥 쪽 포트가 비어 있어야 한다 (다른 것이 답하면 토큰이 그리로 간다)
if nc -z 127.0.0.1 "$LOCAL_PORT" 2>/dev/null; then
  echo "맥 쪽 포트 ${LOCAL_PORT}를 이미 무엇이 쓰고 있다 (다른 admin.sh?) — 끄거나 LOCAL_PORT로 바꾼다" >&2
  exit 1
fi

# 2) 토큰: 노드 .env에서 셸 변수로만 (터널보다 먼저 — SSH 암호 묻기가 겹치지 않게)
token=$(ssh -F "$SSH_CONFIG" "$ADMIN_HOST" "grep -m1 '^ADMIN_TOKEN=' ~/$NODE_DIR/.env | cut -d= -f2-" || true)
token=$(clean "$token")
[ -n "$token" ] || { echo "노드 ~/$NODE_DIR/.env에 ADMIN_TOKEN이 없다 (또는 SSH 실패)" >&2; exit 1; }

# 3) 터널 (맥 쪽도 127.0.0.1에만)
ssh -F "$SSH_CONFIG" -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 \
  -L "127.0.0.1:$LOCAL_PORT:127.0.0.1:$REMOTE_PORT" "$ADMIN_HOST" &
TUNNEL_PID=$!

# 4) 페이지 기다림 → 브라우저
base="http://127.0.0.1:$LOCAL_PORT/admin/"
wait_page "$base" "$TUNNEL_PID"
open_page "$base" "$token"
token=""
echo "열었다: $base ($ADMIN_HOST 관리 포트 $REMOTE_PORT) — 터널 열림, Ctrl-C로 닫기"
wait "$TUNNEL_PID" || true
TUNNEL_PID=""
echo "터널이 끝났다" >&2
