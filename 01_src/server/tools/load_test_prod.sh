#!/bin/bash
# 운영 모양 부하 테스트 (구현사항 207 바뀜 1-3): 운영 이미지 서버 + PostgreSQL 17을 도커로, 운영 노드·관리형 DB micro와
# 같은 CPU·메모리 한도로 띄우고 relay 봇을 붙인다. 운영 주소에는 붙지 않는다 (--url을 받지 않는다).
#   tools/load_test_prod.sh [--server-mem 3200m] [--server-cpus 2] [--pg-mem 1g] [--pg-cpus 2] -- --pairs 50,100 --meta-sec 20 …
# SERVER_ARGS='--econ.audit.coop-sample=0' 처럼 서버 설정을 바꿔 볼 수 있다 (비교용). JAVA_EXTRA='-Xlog:gc:stdout' 처럼 JVM 인자를 더할 수 있다 (기본 없음 = 이미지의 운영 값 그대로).
# SERVER_IMAGE=<이미지>면 빌드하지 않고 그 이미지를 쓴다. 스크립트가 빌드한 이미지는 끝에 지운다 (KEEP_IMAGE=1이면 남김).
# 끝나면(오류여도) 컨테이너·네트워크·익명 볼륨을 지운다.
set -uo pipefail
cd "$(dirname "$0")/.."
SERVER_DIR=$(pwd)
SRC_DIR=$(cd "$SERVER_DIR/.." && pwd)
OUT_DIR="$SERVER_DIR/build/load"
mkdir -p "$OUT_DIR"

SERVER_MEM=3200m; SERVER_CPUS=2; PG_MEM=1g; PG_CPUS=2
while [ $# -gt 0 ]; do
  case "$1" in
    --server-mem) SERVER_MEM=$2; shift 2 ;;
    --server-cpus) SERVER_CPUS=$2; shift 2 ;;
    --pg-mem) PG_MEM=$2; shift 2 ;;
    --pg-cpus) PG_CPUS=$2; shift 2 ;;
    --) shift; break ;;
    *) echo "모르는 인자: $1 (relay 인자는 -- 뒤에)"; exit 2 ;;
  esac
done
for a in "$@"; do
  case "$a" in --url|--version|--server-stats|--db-stats) echo "$a 는 스크립트가 정한다"; exit 2 ;; esac
done

# deploy/node/compose.yaml의 db 이미지 그대로
PG_IMAGE='postgres:17-alpine@sha256:b0f9560a2de083e2cc7382e75f808c7381a32852a7ec49117deedb300e552b24'
NAME="fabload-$(python3 -c 'import secrets; print(secrets.token_hex(4))')"
NET="$NAME-net"
PG="$NAME-pg"
SRV="$NAME-server"
PG_PASSWORD=$(python3 -c 'import secrets; print(secrets.token_hex(16))')
BUILT=""
IMAGE="${SERVER_IMAGE:-}"
SAMPLER=""

cleanup() {
  [ -n "$SAMPLER" ] && kill "$SAMPLER" 2>/dev/null
  docker logs "$SRV" > "$OUT_DIR/prod_server.log" 2>&1 || true
  docker rm -f -v "$SRV" "$PG" >/dev/null 2>&1
  docker network rm "$NET" >/dev/null 2>&1
  if [ -n "$BUILT" ] && [ "${KEEP_IMAGE:-0}" != "1" ]; then docker rmi "$BUILT" >/dev/null 2>&1; fi
  echo "정리: 컨테이너 ${SRV}, ${PG}, 네트워크 ${NET} 지움"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

if [ -z "$IMAGE" ]; then
  IMAGE="$NAME-image:local"
  echo "운영 이미지 빌드 (deploy/Dockerfile) → $IMAGE"
  docker build -q -f "$SRC_DIR/deploy/Dockerfile" -t "$IMAGE" "$SRC_DIR" >/dev/null || { echo "이미지 빌드 실패"; exit 1; }
  BUILT="$IMAGE"
fi

docker network create "$NET" >/dev/null || exit 1
# 관리형 DB micro (1GB) 흉내: 연결 상한·공유 버퍼는 RDS 계열 기본 공식(메모리의 1/4)에 가깝게
docker run -d --name "$PG" --network "$NET" --cpus "$PG_CPUS" --cpuset-cpus 2,3 --memory "$PG_MEM" \
  -e POSTGRES_DB=fabdefense -e POSTGRES_USER=fab -e POSTGRES_PASSWORD="$PG_PASSWORD" \
  -p 127.0.0.1::5432 "$PG_IMAGE" \
  -c max_connections=100 -c shared_buffers=256MB -c effective_cache_size=512MB >/dev/null || exit 1
for i in $(seq 1 60); do
  docker exec "$PG" pg_isready -U fab -d fabdefense >/dev/null 2>&1 && break
  sleep 1
done

# 노드 compose와 같은 한도. 다른 것은 봇 한 IP 때문의 IP당 연결·등록 제한 끔뿐 (287 §7)
docker run -d --name "$SRV" --network "$NET" --cpus "$SERVER_CPUS" --cpuset-cpus 0,1 --memory "$SERVER_MEM" \
  --read-only --tmpfs /tmp:size=256m,mode=1777 --tmpfs /home/fab:size=64m,mode=1777 \
  --cap-drop ALL --security-opt no-new-privileges:true --pids-limit 1024 \
  -e JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=50 -XX:+ExitOnOutOfMemoryError ${JAVA_EXTRA:-}" \
  -e NODE_ID=n2 -e DB_URL="jdbc:postgresql://$PG:5432/fabdefense" -e DB_USER=fab -e DB_PASSWORD="$PG_PASSWORD" \
  -p 127.0.0.1::8080 "$IMAGE" \
  --game.max-connections-per-ip=0 --game.register-per-ip-hour=0 ${SERVER_ARGS:-} >/dev/null || exit 1
PORT=$(docker port "$SRV" 8080/tcp | head -1 | sed 's/.*://')
ok=""
for i in $(seq 1 120); do
  if curl -fs "http://127.0.0.1:$PORT/healthz" >/dev/null 2>&1; then ok=1; break; fi
  if [ "$(docker inspect -f '{{.State.Running}}' "$SRV" 2>/dev/null)" != "true" ]; then break; fi
  sleep 1
done
[ -z "$ok" ] && { echo "서버가 뜨지 않았다"; docker logs "$SRV" 2>&1 | tail -30; exit 1; }
echo "서버 $SRV (127.0.0.1:$PORT, 메모리 $SERVER_MEM, CPU $SERVER_CPUS) · DB $PG (메모리 $PG_MEM, CPU $PG_CPUS)"

S="$OUT_DIR/prod_server_stats.txt"; D="$OUT_DIR/prod_db_stats.txt"; L="$OUT_DIR/prod_db_locks.txt"
: > "$S"; : > "$D"; : > "$L"
python3 - "$SRV" "$PG" "$S" "$D" "$L" <<'PY' &
import subprocess, sys, time
srv, pg, sf, df, lf = sys.argv[1:6]
UNIT = {"B": 1 / 1024, "KiB": 1, "MiB": 1024, "GiB": 1024 * 1024, "kB": 1000 / 1024, "MB": 1e6 / 1024, "GB": 1e9 / 1024}
def kb(s):
    s = s.strip()
    for u in sorted(UNIT, key=len, reverse=True):
        if s.endswith(u):
            return float(s[: -len(u)]) * UNIT[u]
    return 0.0
Q = ("SELECT count(*) FILTER (WHERE wait_event_type = 'Lock'), count(*) FILTER (WHERE state = 'active'), count(*) "
     "FROM pg_stat_activity WHERE datname = 'fabdefense'")
while True:
    try:
        out = subprocess.run(["docker", "stats", "--no-stream", "--format", "{{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}", srv, pg],
                             capture_output=True, text=True, timeout=20).stdout
        now = int(time.time() * 1000)
        for line in out.splitlines():
            name, cpu, mem = line.split("\t")
            row = f"{now} {cpu.rstrip('%')} {kb(mem.split('/')[0]):.0f}\n"
            with open(sf if name == srv else df, "a") as f:
                f.write(row)
        q = subprocess.run(["docker", "exec", pg, "psql", "-U", "fab", "-d", "fabdefense", "-tAF", " ", "-c", Q],
                           capture_output=True, text=True, timeout=10).stdout.strip()
        if q:
            with open(lf, "a") as f:
                f.write(f"{int(time.time() * 1000)} {q}\n")
    except Exception:
        pass
    time.sleep(1)
PY
SAMPLER=$!

./gradlew -q loadTest -Pargs="relay --url ws://127.0.0.1:$PORT/ws --version $(tools/data_version.sh) --server-stats $S --db-stats $D $*"
RC=$?

echo "--- 서버 컨테이너"
docker inspect -f 'OOMKilled={{.State.OOMKilled}} 재시작={{.RestartCount}} 실행 중={{.State.Running}}' "$SRV"
docker logs "$SRV" 2>&1 | awk '/ WARN /{w++} / ERROR /{e++} /java.lang.OutOfMemoryError/{o++} /Connection is not available/{h++} END{printf "로그: WARN %d, ERROR %d, OutOfMemoryError %d, 커넥션 풀 시간 초과 %d\n", w, e, o, h}'
echo "--- DB"
python3 - "$L" <<'PY'
import sys
rows = [list(map(int, l.split()[1:4])) for l in open(sys.argv[1]) if len(l.split()) == 4]
if rows:
    print(f"잠금 대기 최대 {max(r[0] for r in rows)}, 활성 질의 최대 {max(r[1] for r in rows)}, 연결 최대 {max(r[2] for r in rows)} (표본 {len(rows)}개)")
PY
docker exec "$PG" psql -U fab -d fabdefense -tA -c "SELECT 'profiles '||(SELECT count(*) FROM profiles)||', match_book '||(SELECT count(*) FROM match_book)||', match_audits '||(SELECT count(*) FROM match_audits)||', play_events '||(SELECT count(*) FROM play_events)||', node_events '||(SELECT count(*) FROM node_events)" 2>/dev/null
docker exec "$PG" psql -U fab -d fabdefense -tA -c "SELECT 'commit '||xact_commit||', rollback '||xact_rollback||', deadlocks '||deadlocks||', blks_read '||blks_read||', blks_hit '||blks_hit FROM pg_stat_database WHERE datname = 'fabdefense'" 2>/dev/null
exit $RC
