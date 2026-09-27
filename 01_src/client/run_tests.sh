#!/bin/bash
# 헤드리스 테스트 실행. 인자는 GUT 옵션으로 넘긴다 (예: -gselect=test_det_rng — 파일 이름에 이 글자가 들어간 테스트만)
# GUT는 테스트 스크립트가 파싱에 실패하면 그 파일을 건너뛰고 종료 코드 0을 낸다. 그래서 출력에서 파싱 오류를 찾아 실패로 바꾼다.
set -uo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")"
# 기기 연동용 dev_server.txt(gitignore)가 있으면 테스트가 켜 둔 서버에 실제로 붙는다 — 도는 동안 치워 둔다
if [ -f dev_server.txt ]; then
  held=$(mktemp)
  mv dev_server.txt "$held"
  trap 'mv "$held" dev_server.txt' EXIT
fi
"$GODOT" --headless --path . --import >/dev/null 2>&1
log=$(mktemp)
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd "$@" 2>&1 | tee "$log"
rc=${PIPESTATUS[0]}
if grep -a -q -E "Parse Error|Failed to load script" "$log"; then
  echo "run_tests.sh: 파싱에 실패한 스크립트가 있다 (위 SCRIPT ERROR 참고)" >&2
  rc=1
fi
rm -f "$log"
exit "$rc"
