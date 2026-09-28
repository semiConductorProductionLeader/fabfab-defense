#!/usr/bin/env bash
# 노드 목록 → nodes.caddy (구현사항 248 §3). 게이트웨이 폴더에서:
#   ./gen_nodes.sh            # .env의 NODES="n1=10.0.0.11:8080 n2=10.0.0.12:8080"
#   NODES="…" ./gen_nodes.sh  # 환경 변수가 먼저
# 만드는 조각 둘: (pool) = /ws 묶음의 upstream·부하 분산·헬스 체크, (node_routes) = /ws/n/<노드> 경로마다 한 줄.
# 헬스 체크: 노드가 둘 이상이면 /readyz (드레인 중인 노드를 뺀다), 하나면 /healthz —
#   한 대를 드레인할 때 빼 버리면 받을 노드가 없어 메타·재접속까지 막힌다. 한 대면 드레인 중에도 붙고, 새 판만 DRAINING으로 거절된다.
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${NODES:-}" ] && [ -f .env ]; then
  NODES=$(sed -n 's/^NODES=//p' .env | tail -1 | tr -d '"'"'")
fi
[ -n "${NODES:-}" ] || { echo "NODES가 필요하다 (예: NODES=\"n1=10.0.0.11:8080\")" >&2; exit 1; }

ups=()
routes=""
seen=" "
for entry in $NODES; do
  id=${entry%%=*}
  addr=${entry#*=}
  [[ "$entry" == *=* ]] || { echo "모양이 틀림: $entry (노드=주소:포트)" >&2; exit 1; }
  [[ "$id" =~ ^[a-z0-9][a-z0-9-]{0,31}$ ]] || { echo "노드 이름이 틀림: $id ([a-z0-9][a-z0-9-]{0,31})" >&2; exit 1; }
  [[ "$addr" =~ ^[A-Za-z0-9.-]+:[0-9]{1,5}$ ]] || { echo "주소가 틀림: $addr (호스트:포트)" >&2; exit 1; }
  [[ "$seen" == *" $id "* ]] && { echo "노드 이름이 겹침: $id" >&2; exit 1; }
  seen+="$id "
  ups+=("$addr")
  routes+="	handle /ws/n/$id {
		reverse_proxy $addr {
			stream_close_delay 1h
		}
	}
"
done
health=/readyz
[ ${#ups[@]} -eq 1 ] && health=/healthz

tmp=$(mktemp)
cat > "$tmp" <<EOF
# gen_nodes.sh가 만든다 — 손으로 고치지 않는다 (노드 ${#ups[@]}개)
(pool) {
	to ${ups[*]}
	lb_policy least_conn
	lb_try_duration 5s
	lb_try_interval 250ms
	health_uri $health
	health_interval 3s
	health_timeout 2s
	health_status 200
	fail_duration 10s
	stream_close_delay 1h
}

(node_routes) {
$routes}
EOF
# 같은 파일에 덮어쓴다 (컨테이너는 폴더를 묶어 보므로 새 파일로 바꿔도 되지만, 내용이 같으면 건드리지 않는다)
if [ -f nodes.caddy ] && cmp -s "$tmp" nodes.caddy; then
  rm -f "$tmp"
  echo "nodes.caddy 그대로 (노드 ${#ups[@]}개)"
else
  cat "$tmp" > nodes.caddy
  rm -f "$tmp"
  echo "nodes.caddy 만듦 (노드 ${#ups[@]}개, 헬스 $health)"
fi
