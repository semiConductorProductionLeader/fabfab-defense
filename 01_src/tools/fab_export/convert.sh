#!/bin/bash
# 전작 TypeScript 데이터 → 01_src/client/data/*.json
# 사용: 01_src/tools/fab_export/convert.sh  (저장소 루트에서)
set -euo pipefail
FAB_WEB="${FAB_WEB:-$HOME/Documents/Work/05.FabDefense/SlotSemiconductorDefense/01_src/web}"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${OUT:-$HERE/../../client/data}"
TMP="$(mktemp -d)"
"$FAB_WEB/node_modules/.bin/esbuild" "$HERE/entry.ts" --bundle --platform=node --format=esm \
  --alias:fab="$FAB_WEB/src" --outfile="$TMP/export.mjs" --log-level=warning
node "$TMP/export.mjs" > "$TMP/fab_raw.json"
node "$HERE/convert.mjs" "$TMP/fab_raw.json" "$OUT"
rm -rf "$TMP"
