#!/usr/bin/env bash
# 운영 DB 백업 (구현사항 238 §6). VM의 이 폴더에서 하루 한 번 (cron):
#   15 4 * * * cd /home/ubuntu/fab/deploy && ./backup.sh >> backups/backup.log 2>&1
# 되살리기: docker compose -f compose.prod.yaml exec -T db pg_restore -U fab -d fabdefense --clean < backups/<파일>.dump
set -euo pipefail
cd "$(dirname "$0")"
KEEP="${KEEP:-14}"
mkdir -p backups
out="backups/fab-$(date +%Y%m%d-%H%M).dump"
docker compose -f compose.prod.yaml exec -T db pg_dump -U fab -d fabdefense -Fc > "$out.part"
mv "$out.part" "$out"
echo "$(date '+%F %T') 백업 $out ($(du -h "$out" | cut -f1))"
# 오래된 것부터 지운다
ls -1t backups/fab-*.dump | tail -n +"$((KEEP + 1))" | xargs -r rm -f
