#!/usr/bin/env bash
# 롤링 배포 (구현사항 248 §8-2). 맥에서도, GitHub Actions에서도 같은 스크립트.
#   rollout.sh gateway          # 게이트웨이 설정(Caddyfile·nodes.caddy·compose) 올리고 다시 읽기 (열린 WebSocket은 그대로)
#   rollout.sh nodes [노드…]    # 노드마다 차례로: 이미지 받기 → 드레인 → 판이 끝나길 기다림 → 새 이미지로 다시 만듦 → 준비 확인
# 환경 변수:
#   GATEWAY        ubuntu@<게이트웨이 고정 IP>            (LOCAL_ROOT면 필요 없음)
#   NODES          "n1=10.0.0.11 n2=10.0.0.12"            노드 이름=사설 IP (게이트웨이를 거쳐 SSH)
#   IMAGE          ghcr.io/<소유자>/<저장소>-server:<커밋>  (nodes에 필요)
#   SSH_KEY        개인 키 파일 (없으면 ssh 기본)          SSH_USER  노드 사용자 (기본 ubuntu)
#   KNOWN_HOSTS    known_hosts 파일 (있으면 그것만 믿는다; 없으면 처음 보는 호스트를 받아 적는다)
#   NODE_DIR       노드의 폴더 (기본 fab/node)            GATEWAY_DIR  게이트웨이 폴더 (기본 fab/gateway)
#   DRAIN_TIMEOUT  판이 끝나길 기다리는 최대 초 (기본 3600)   DRAIN_GRACE  그 뒤 더 기다리는 초 (기본 20)
#   READY_TIMEOUT  새 서버가 준비될 때까지 최대 초 (기본 180)
#   DOMAIN         있으면 배포 뒤 https://<DOMAIN>/ws/n/<노드> 악수(101)로 게이트웨이 → 노드 길을 본다 (CHECK_BASE로 바꿀 수 있다)
#   GHCR_PULL_USER·GHCR_PULL_TOKEN  노드가 GHCR에서 받을 읽기 토큰 (없으면 노드에 이미 docker login 되어 있어야 한다)
#   GATEWAY_NODES  게이트웨이 .env의 NODES (없으면 NODES에 :8080)
#   LOCAL_ROOT     SSH 대신 이 폴더의 <노드>·gateway 폴더에서 돈다 (local_cluster_check.sh)   SKIP_PULL=1  이미지 받기 안 함
# 비밀값은 명령줄·로그에 나오지 않는다 (set -x 안 씀, 토큰은 원격 bash의 표준 입력으로만).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
MODE="${1:-}"
[ $# -gt 0 ] && shift
case "$MODE" in
  gateway|nodes) ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac
SSH_USER="${SSH_USER:-ubuntu}"
NODE_DIR="${NODE_DIR:-fab/node}"
GATEWAY_DIR="${GATEWAY_DIR:-fab/gateway}"
DRAIN_TIMEOUT="${DRAIN_TIMEOUT:-3600}"
DRAIN_GRACE="${DRAIN_GRACE:-20}"
READY_TIMEOUT="${READY_TIMEOUT:-180}"
LOCAL_ROOT="${LOCAL_ROOT:-}"
CHECK_BASE="${CHECK_BASE:-${DOMAIN:+https://$DOMAIN}}"
for v in DRAIN_TIMEOUT DRAIN_GRACE READY_TIMEOUT; do
  [[ "${!v}" =~ ^[0-9]+$ ]] || { echo "${v}는 숫자여야 한다" >&2; exit 2; }
done
for v in NODE_DIR GATEWAY_DIR; do
  [[ "${!v}" =~ ^[A-Za-z0-9._/-]+$ ]] || { echo "$v 모양이 틀림" >&2; exit 2; }
done

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# 노드 목록: 이름 → 사설 IP
NODE_IDS=()
NODE_HOSTS=()
for entry in ${NODES:-}; do
  id=${entry%%=*}
  host=${entry#*=}
  [[ "$entry" == *=* && "$id" =~ ^[a-z0-9][a-z0-9-]{0,31}$ && "$host" =~ ^[A-Za-z0-9.-]+$ ]] \
    || { echo "NODES 모양이 틀림: $entry (이름=사설IP)" >&2; exit 2; }
  NODE_IDS+=("$id")
  NODE_HOSTS+=("$host")
done
[ ${#NODE_IDS[@]} -gt 0 ] || { echo "NODES가 필요하다 (예: NODES=\"n1=10.0.0.11\")" >&2; exit 2; }

# SSH 설정 파일 하나: 게이트웨이를 점프 호스트로 (ProxyJump도 같은 파일을 쓴다)
SSH_CFG="$WORK/ssh_config"
if [ -z "$LOCAL_ROOT" ]; then
  [ -n "${GATEWAY:-}" ] || { echo "GATEWAY가 필요하다 (예: ubuntu@1.2.3.4)" >&2; exit 2; }
  gw_user=${GATEWAY%@*}
  gw_host=${GATEWAY#*@}
  [ "$gw_user" = "$GATEWAY" ] && gw_user="$SSH_USER"
  [[ "$gw_host" =~ ^[A-Za-z0-9.-]+$ && "$gw_user" =~ ^[a-z_][a-z0-9_-]*$ ]] || { echo "GATEWAY 모양이 틀림" >&2; exit 2; }
  {
    printf 'Host fab-gateway\n  HostName %s\n  User %s\n' "$gw_host" "$gw_user"
    for i in "${!NODE_IDS[@]}"; do
      printf 'Host fab-%s\n  HostName %s\n  User %s\n  ProxyJump fab-gateway\n' "${NODE_IDS[$i]}" "${NODE_HOSTS[$i]}" "$SSH_USER"
    done
    printf 'Host *\n  BatchMode yes\n  ConnectTimeout 15\n  ServerAliveInterval 30\n  ServerAliveCountMax 6\n'
    if [ -n "${SSH_KEY:-}" ]; then printf '  IdentityFile %s\n  IdentitiesOnly yes\n' "$SSH_KEY"; fi
    if [ -n "${KNOWN_HOSTS:-}" ]; then
      printf '  UserKnownHostsFile %s\n  StrictHostKeyChecking yes\n' "$KNOWN_HOSTS"
    else
      printf '  StrictHostKeyChecking accept-new\n'
    fi
  } > "$SSH_CFG"
fi

# 대상(gateway 또는 노드 이름)의 폴더에서 bash 스크립트를 돈다. 스크립트는 표준 입력으로 (명령줄에 값이 나오지 않게).
# 함수 하나로 싸서 bash가 끝까지 읽은 뒤 표준 입력 없이 돌린다 — docker compose exec 등이 남은 스크립트를 먹지 않게
run_on() {
  local target=$1 dir=$2
  local script="__fab_run() {
$3
}
__fab_run < /dev/null"
  if [ -n "$LOCAL_ROOT" ]; then
    (cd "$LOCAL_ROOT/$target" && bash -s) <<< "$script"
  else
    ssh -F "$SSH_CFG" "fab-$target" "mkdir -p '$dir' && cd '$dir' && bash -s" <<< "$script"
  fi
}

# 파일들을 대상 폴더로
put_on() {
  local target=$1 dir=$2; shift 2
  if [ -n "$LOCAL_ROOT" ]; then
    mkdir -p "$LOCAL_ROOT/$target"
    cp "$@" "$LOCAL_ROOT/$target/"
  else
    ssh -F "$SSH_CFG" "fab-$target" "mkdir -p '$dir'"
    scp -q -F "$SSH_CFG" "$@" "fab-$target:$dir/"
  fi
}

# 변수 줄 (원격 스크립트 앞에 붙인다, 값은 셸 인용)
vars() {
  local out="" v
  for v in "$@"; do out+=$(printf '%s=%q' "$v" "${!v:-}")$'\n'; done
  printf '%s' "$out"
}

# 게이트웨이 → 노드 길: WebSocket 악수가 101이면 된다 (연결은 곧 끊는다)
check_route() {
  local id=$1 code=""
  [ -n "$CHECK_BASE" ] || return 0
  for _ in 1 2 3 4 5 6; do
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 --http1.1 \
      -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
      -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' "$CHECK_BASE/ws/n/$id" || true)
    [ "$code" = "101" ] && { echo "  게이트웨이 → $id 악수 101"; return 0; }
    sleep 5
  done
  echo "실패: 게이트웨이 → $id 악수 ($code)" >&2
  return 1
}

rollout_gateway() {
  local gnodes="${GATEWAY_NODES:-}"
  if [ -z "$gnodes" ]; then
    for i in "${!NODE_IDS[@]}"; do gnodes+="${NODE_IDS[$i]}=${NODE_HOSTS[$i]}:8080 "; done
    gnodes=${gnodes% }
  fi
  echo "== 게이트웨이: 노드 $gnodes"
  put_on gateway "$GATEWAY_DIR" "$HERE/gateway/compose.yaml" "$HERE/gateway/Caddyfile" "$HERE/gateway/gen_nodes.sh" \
    "$HERE/gateway/gateway.env.example"
  local GNODES="$gnodes" GDOMAIN="${DOMAIN:-}"
  run_on gateway "$GATEWAY_DIR" "$(vars GNODES GDOMAIN)
set -euo pipefail
chmod +x gen_nodes.sh
if [ ! -f .env ]; then
  [ -n \"\$GDOMAIN\" ] || { echo '게이트웨이 .env가 없다 (gateway.env.example로 만들거나 DOMAIN을 준다)' >&2; exit 1; }
  printf 'DOMAIN=%s\n' \"\$GDOMAIN\" > .env
fi
grep -v '^NODES=' .env > .env.new || true
printf 'NODES=\"%s\"\n' \"\$GNODES\" >> .env.new
cat .env.new > .env && rm -f .env.new
NODES=\"\$GNODES\" ./gen_nodes.sh
if [ -n \"\$(docker compose ps -q --status running caddy)\" ]; then
  docker compose up -d
  docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
  echo '  다시 읽음'
else
  docker compose up -d
  echo '  띄움'
fi
"
}

rollout_node() {
  local id=$1
  echo "== 노드 $id: $IMAGE"
  put_on "$id" "$NODE_DIR" "$HERE/node/compose.yaml" "$HERE/node/node.env.example" "$HERE/backup.sh"
  local NID="$id" SKIP="${SKIP_PULL:-}" PRUNE=""
  [ -z "$LOCAL_ROOT" ] && PRUNE=1
  run_on "$id" "$NODE_DIR" "$(vars NID IMAGE SKIP PRUNE DRAIN_TIMEOUT DRAIN_GRACE READY_TIMEOUT GHCR_PULL_USER GHCR_PULL_TOKEN)
set -euo pipefail
umask 077
[ -f .env ] || { echo \"노드 \$NID: .env가 없다 (node.env.example로 만든다)\" >&2; exit 1; }
grep -q '^ADMIN_TOKEN=..*' .env || { echo \"노드 \$NID: .env의 ADMIN_TOKEN이 비었다 — 드레인할 수 없다\" >&2; exit 1; }
got=\$(sed -n 's/^NODE_ID=//p' .env | tail -1)
[ \"\$got\" = \"\$NID\" ] || { echo \"노드 \$NID: .env의 NODE_ID(\$got)가 다르다\" >&2; exit 1; }
grep -v '^SERVER_IMAGE=' .env > .env.new || true
printf 'SERVER_IMAGE=%s\n' \"\$IMAGE\" >> .env.new
cat .env.new > .env && rm -f .env.new
if [ -z \"\$SKIP\" ]; then
  if [ -n \"\$GHCR_PULL_TOKEN\" ]; then
    printf '%s' \"\$GHCR_PULL_TOKEN\" | docker login ghcr.io -u \"\${GHCR_PULL_USER:-token}\" --password-stdin >/dev/null
  fi
  docker compose pull -q server
fi
admin() {
  docker compose exec -T server sh -c 'curl -fsS -X '\"\$1\"' -H \"X-Admin-Token: \$ADMIN_TOKEN\" http://127.0.0.1:8080/admin/drain'
}
num() { printf '%s' \"\$2\" | sed -n 's/.*\"'\"\$1\"'\":\\([0-9]*\\).*/\\1/p'; }
if [ -n \"\$(docker compose ps -q --status running server)\" ]; then
  s=\$(admin POST) || { echo \"노드 \$NID: 드레인을 시작하지 못했다 (옛 서버·토큰 확인)\" >&2; exit 1; }
  echo \"  드레인 시작 \$s\"
  start=\$(date +%s)
  miss=0
  while :; do
    s=\$(admin GET 2>/dev/null) || s=''
    if [ -z \"\$s\" ]; then
      miss=\$((miss + 1))
      [ \$miss -ge 3 ] && { echo '  서버가 답하지 않는다 — 기다리지 않고 바꾼다'; break; }
    else
      miss=0
      m=\$(num matches \"\$s\")
      r=\$(num open_results \"\$s\")
      [ \"\$m\" = 0 ] && [ \"\$r\" = 0 ] && { echo \"  판 없음 \$s\"; break; }
    fi
    el=\$(( \$(date +%s) - start ))
    [ \$el -ge \$DRAIN_TIMEOUT ] && { echo \"  \${DRAIN_TIMEOUT}초 지남 — 남은 판을 두고 바꾼다 \$s\"; break; }
    [ \$(( el % 60 )) -lt 10 ] && echo \"  기다림 \${el}초 \$s\"
    sleep 10
  done
  sleep \"\$DRAIN_GRACE\"
fi
docker compose up -d --force-recreate server
start=\$(date +%s)
until [ \"\$(docker compose exec -T server curl -fs http://127.0.0.1:8080/readyz 2>/dev/null)\" = ready ]; do
  if [ \$(( \$(date +%s) - start )) -ge \$READY_TIMEOUT ]; then
    echo \"노드 \$NID: \${READY_TIMEOUT}초 안에 준비되지 않았다 — 여기서 멈춘다\" >&2
    docker compose logs --tail 40 server >&2 || true
    exit 1
  fi
  sleep 3
done
echo \"  준비됨 (\$(( \$(date +%s) - start ))초)\"
if [ -n \"\$PRUNE\" ]; then docker image prune -af --filter until=168h >/dev/null 2>&1 || true; fi
"
  check_route "$id"
}

case "$MODE" in
  gateway)
    rollout_gateway
    ;;
  nodes)
    [ -n "${IMAGE:-}" ] || { echo "IMAGE가 필요하다" >&2; exit 2; }
    [[ "$IMAGE" =~ ^[a-z0-9][a-z0-9._/:@-]*$ ]] || { echo "IMAGE 모양이 틀림" >&2; exit 2; }
    want=("$@")
    for id in "${NODE_IDS[@]}"; do
      if [ ${#want[@]} -gt 0 ] && [[ " ${want[*]} " != *" $id "* ]]; then continue; fi
      rollout_node "$id"
    done
    ;;
esac
echo "끝"
