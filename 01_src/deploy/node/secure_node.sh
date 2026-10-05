#!/usr/bin/env bash
# 노드 폴더 정리 (구현사항 305 §2-5·§5·§6). rollout.sh가 배포마다 노드 폴더(~/fab/node)에서 부른다. 손으로도: ./secure_node.sh
#   1) 비밀 파일 권한: .env·.env.*·backup.env 600, backups/ 700(파일 600),
#      secrets/ 2750 + 파일 640, 무리 10001(서버 컨테이너 사용자 fab — 읽어야 한다). 무리 바꾸기는 sudo -n (안 되면 경고만)
#   2) 백업 cron: backup.env(또는 .env)에 BACKUP_SCHEDULE이 있으면 crontab의 ./backup.sh 줄을 그 한 줄로 맞춘다 (없으면 손대지 않음)
#   3) ADMIN_TOKEN 길이가 32자보다 짧으면 경고 (관리 포트가 꺼진다). 값은 찍지 않는다
#   --local: sudo·crontab을 건드리지 않는다 (맥의 local_cluster_check.sh)
# 서비스를 다시 시작하지 않는다. 비밀 값은 읽어 찍지 않는다 (길이·이름만).
set -euo pipefail
cd "$(dirname "$0")"
LOCAL=""
[ "${1:-}" = --local ] && LOCAL=1
SERVER_GID=10001

# 1) 권한
for f in .env .env.* backup.env; do
  [ -f "$f" ] && chmod 600 "$f"
done
if [ -d backups ]; then
  chmod 700 backups
  find backups -maxdepth 1 -type f -exec chmod 600 {} +
fi
if [ -d secrets ] && [ -z "$LOCAL" ]; then
  if sudo -n chgrp -R "$SERVER_GID" secrets 2>/dev/null && sudo -n chmod 2750 secrets 2>/dev/null; then
    find secrets -maxdepth 1 -type f -exec chmod 640 {} +
  else
    echo "  경고: secrets/ 무리를 $SERVER_GID로 못 바꿨다 (sudo -n 안 됨) — 권한 그대로 (README §1-6)" >&2
  fi
fi

# 2) 백업 cron
conf() {
  local f v
  for f in backup.env .env; do
    [ -f "$f" ] || continue
    v=$({ grep -E "^$1=" "$f" || true; } | tail -1 | cut -d= -f2- | tr -d '\r')
    v=${v#\"}; v=${v%\"}; v=${v#\'}; v=${v%\'}
    [ -n "$v" ] && { printf '%s' "$v"; return 0; }
  done
  return 0
}
sched=$(conf BACKUP_SCHEDULE)
if [ -n "$sched" ] && [ -z "$LOCAL" ]; then
  if [[ "$sched" =~ ^[0-9*/,-]+( [0-9*/,-]+){4}$ ]]; then
    line="$sched cd $(pwd) && ./backup.sh >> backups/backup.log 2>&1 # fab-backup"
    cur=$(crontab -l 2>/dev/null || true)
    new=$(printf '%s\n' "$cur" | { grep -v -e '# fab-backup$' -e '/backup\.sh' || true; } | sed '/./,$!d'; printf '%s\n' "$line")
    if [ "$cur" != "$new" ]; then
      printf '%s\n' "$new" | crontab -
      echo "  백업 cron: $sched (UTC)"
    fi
  else
    echo "  경고: BACKUP_SCHEDULE 모양이 틀림 (cron 다섯 칸) — crontab 그대로" >&2
  fi
fi

# 3) 운영자 토큰 길이 (305 §6)
if [ -f .env ]; then
  n=$(conf ADMIN_TOKEN | awk '{ print length }')
  if [ "${n:-0}" -lt 32 ]; then
    echo "  경고: ADMIN_TOKEN이 ${n:-0}자 — 32자보다 짧으면 관리 포트(운영자 페이지)가 꺼진다 (openssl rand -hex 24로 바꾼다)" >&2
  fi
fi
