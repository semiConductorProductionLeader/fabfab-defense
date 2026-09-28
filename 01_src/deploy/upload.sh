#!/usr/bin/env bash
# 맥 → 서버 VM으로 소스를 올린다 (구현사항 238 §8). 원격 저장소가 없어서 rsync로 보낸다.
#   deploy/upload.sh ubuntu@<호스트> [대상 폴더, 기본 ~/fab]
# 서명 비밀·빌드 결과·개발 DB·.env는 보내지 않는다. VM의 deploy/.env·secrets/·backups/는 지우지 않는다.
set -euo pipefail
cd "$(dirname "$0")/.."
HOST="${1:?사용: deploy/upload.sh <사용자>@<호스트> [대상 폴더]}"
DEST="${2:-fab}"
rsync -az --delete \
  --exclude signing/ --exclude store/ --exclude tools/ \
  --exclude .DS_Store --exclude .gradle/ --exclude build/ --exclude .godot/ \
  --exclude server/server-data/ --exclude server/.env --exclude server/.idea/ \
  --exclude client/android/ --exclude client/android_plugins/ --exclude client/ios_plugins/ \
  --exclude client/dev_server.txt \
  --exclude deploy/.env --exclude deploy/secrets/ --exclude deploy/backups/ \
  ./ "$HOST:$DEST/"
echo "올림: $HOST:$DEST — VM에서: cd $DEST/deploy && docker compose -f compose.prod.yaml up -d --build"
