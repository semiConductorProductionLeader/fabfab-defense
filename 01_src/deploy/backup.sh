#!/usr/bin/env bash
# 운영 DB 백업 (구현사항 238 §6, 248 §10). 한 대 VM(compose.prod.yaml) 또는 노드 폴더(~/fab/node, compose.yaml)에서 하루 한 번 (cron):
#   15 4 * * * cd /home/ubuntu/fab/node && ./backup.sh >> backups/backup.log 2>&1
# 되살리기: docker compose -f <compose 파일> exec -T db pg_restore -U fab -d fabdefense --clean < backups/<파일>.dump
set -euo pipefail
cd "$(dirname "$0")"
KEEP="${KEEP:-14}"
CF=compose.prod.yaml
[ -f "$CF" ] || CF=compose.yaml
# 관리형 DB(Lightsail)는 자체 자동 백업을 쓴다 (238 §13)
if [ -z "$(docker compose -f "$CF" ps -q db 2>/dev/null)" ]; then
  echo "$(date '+%F %T') db 컨테이너 없음 — 관리형 DB는 콘솔의 자동 백업을 쓴다"
  exit 0
fi
mkdir -p backups
out="backups/fab-$(date +%Y%m%d-%H%M).dump"
docker compose -f "$CF" exec -T db sh -c 'pg_dump -U "$POSTGRES_USER" -d fabdefense -Fc' > "$out.part"
mv "$out.part" "$out"
echo "$(date '+%F %T') 백업 $out ($(du -h "$out" | cut -f1))"
# 오래된 것부터 지운다
ls -1t backups/fab-*.dump | tail -n +"$((KEEP + 1))" | xargs -r rm -f
