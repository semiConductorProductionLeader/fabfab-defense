#!/usr/bin/env bash
# 운영 DB(관리형 PostgreSQL, 공개 모드 꺼짐)에 맥에서 붙기 — SSH 터널 (README §7-2):
#   01_src/deploy/db_tunnel.sh     노드 .env의 DB_URL에서 엔드포인트를 읽어 게이트웨이를 거쳐 127.0.0.1:15432 ← DB:5432 터널.
#                                  비밀번호 파일이 있으면 클립보드에 복사(화면에 안 찍힘). Ctrl-C로 터널을 닫는다.
# 그다음 DataGrip 등에서: Host 127.0.0.1, Port 15432, DB fabdefense, User fab, 비밀번호 붙여넣기, sslmode=require.
# 환경 변수: SSH_CONFIG(기본 ~/.ssh/fab_config), NODE_HOST(DB_URL을 읽을 노드, 기본 fab-n2), JUMP_HOST(터널을 거는 기계, 기본 fab-gw),
#   NODE_DIR(기본 fab/node), LOCAL_PORT(기본 15432), PW_FILE(기본 ~/.config/fabfab/fab-db.password, 없으면 건너뜀)
# 엔드포인트·비밀번호를 파일이나 화면에 쓰지 않는다 (비밀번호는 클립보드로만).
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=backup_lib.sh
. "$HERE/backup_lib.sh"

SSH_CONFIG=${SSH_CONFIG:-$HOME/.ssh/fab_config}
NODE_HOST=${NODE_HOST:-fab-n2}
JUMP_HOST=${JUMP_HOST:-fab-gw}
NODE_DIR=${NODE_DIR:-fab/node}
LOCAL_PORT=${LOCAL_PORT:-15432}
PW_FILE=${PW_FILE:-$HOME/.config/fabfab/fab-db.password}
[ -f "$SSH_CONFIG" ] || { echo "SSH 설정 파일이 없다: $SSH_CONFIG (SSH_CONFIG로 바꾼다)" >&2; exit 2; }
[[ "$NODE_HOST" =~ ^[A-Za-z0-9._-]+$ && "$JUMP_HOST" =~ ^[A-Za-z0-9._-]+$ && "$NODE_DIR" =~ ^[A-Za-z0-9._/-]+$ ]] || { echo "NODE_HOST·JUMP_HOST·NODE_DIR 모양이 틀림" >&2; exit 2; }
[[ "$LOCAL_PORT" =~ ^[0-9]+$ ]] || { echo "포트는 숫자" >&2; exit 2; }
bk_warn_perm "$HOME/.ssh/fab_deploy" "$PW_FILE"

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

# 1) 맥 쪽 포트가 비어 있어야 한다
if nc -z 127.0.0.1 "$LOCAL_PORT" 2>/dev/null; then
  echo "맥 쪽 포트 ${LOCAL_PORT}를 이미 무엇이 쓰고 있다 (다른 db_tunnel.sh? 로컬 PostgreSQL?) — 끄거나 LOCAL_PORT로 바꾼다" >&2
  exit 1
fi

# 2) 노드 .env의 DB_URL에서 호스트·포트·DB 이름만 (jdbc:postgresql://host[:port]/db?...)
read -r host port db < <(ssh -F "$SSH_CONFIG" "$NODE_HOST" \
  "grep -m1 '^DB_URL=' ~/$NODE_DIR/.env | sed -E 's#^DB_URL=jdbc:postgresql://([^/:]+):?([0-9]*)/([^?]*).*#\\1 \\2 \\3#'" || true)
[[ -n "${host:-}" && "$host" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "노드 ~/$NODE_DIR/.env에서 DB_URL을 읽지 못했다 (또는 SSH 실패)" >&2; exit 1; }
port=${port:-5432}; db=${db:-fabdefense}
case "$host" in
  127.0.0.1|localhost|db) echo "노드가 컨테이너 DB($host)를 쓴다 — 관리형 DB가 아니라 이 터널은 뜻이 없다 (README §8)" >&2; exit 1 ;;
esac

# 3) 터널: 게이트웨이(같은 Lightsail 사설망)에서 DB 엔드포인트로. 맥 쪽은 127.0.0.1에만
ssh -F "$SSH_CONFIG" -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 \
  -L "127.0.0.1:$LOCAL_PORT:$host:$port" "$JUMP_HOST" &
TUNNEL_PID=$!
for _ in $(seq 1 40); do
  nc -z 127.0.0.1 "$LOCAL_PORT" 2>/dev/null && break
  kill -0 "$TUNNEL_PID" 2>/dev/null || { echo "터널이 바로 끝났다 (SSH 실패?)" >&2; TUNNEL_PID=""; exit 1; }
  sleep 0.25
done

# 4) 비밀번호는 클립보드로만
if [ -f "$PW_FILE" ] && command -v pbcopy >/dev/null; then
  tr -d '\n' < "$PW_FILE" | pbcopy
  echo "비밀번호를 클립보드에 복사했다 ($PW_FILE)"
else
  echo "비밀번호 파일이 없거나 pbcopy가 없다 — 직접 넣는다" >&2
fi
echo "터널 열림: 127.0.0.1:$LOCAL_PORT → ($JUMP_HOST) → 관리형 DB:$port  |  DB $db, User fab, sslmode=require  —  Ctrl-C로 닫기"
wait "$TUNNEL_PID" || true
TUNNEL_PID=""
echo "터널이 끝났다" >&2
