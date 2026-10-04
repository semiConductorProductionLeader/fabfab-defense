#!/bin/bash
# 앱 판 버전 ("p6-" + 데이터 해시)을 찍는다 (구현사항 289 §1-2). 서버 DataHash·클라이언트 hello와 같은 값.
# 쓰임: ECON_ACCEPTED_VERSIONS에 넣을 이전 출시 버전 알기 — 그 출시 커밋에서 돌린다.
#   01_src/server/tools/data_version.sh                 # 지금 작업 트리
#   01_src/server/tools/data_version.sh <git 커밋·태그>   # 그 커밋의 데이터 (git show)
set -euo pipefail
cd "$(dirname "$0")/../../client/data"
python3 - "${1:-}" <<'PY'
import subprocess, sys
rev = sys.argv[1]
files = ["units.json", "recipes.json", "enemies.json", "waves.json", "rules.json",
         "map_fig8.json", "map_solo.json", "skills.json", "meta.json"]
h = 2166136261
for f in files:
    if rev:
        data = subprocess.run(["git", "show", f"{rev}:./{f}"], check=True, capture_output=True).stdout
    else:
        data = open(f, "rb").read()
    for b in data:
        h = ((h ^ b) * 16777619) & 0xFFFFFFFF
print(f"p6-{h}")
PY
