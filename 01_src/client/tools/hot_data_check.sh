#!/bin/bash
# 데이터 핫 업데이트 배포 전 확인 (구현사항 329 §4-2·§7): 지금 data/를 <git 커밋>(스토어 빌드를 만든 커밋)의 앱이 받는지 본다.
# 그 커밋을 임시 작업 트리로 꺼내 (git worktree) 그 data/를 앱 데이터로, 지금 data/를 받은 데이터로 두고
#  1) 그 커밋의 tools/hot_data_check.gd — 앱과 같은 검사 (그 커밋의 DataBundle.check·DefsLoader·MetaDefs·ViewData)
#  2) 그 커밋의 데이터 시험 tests/data/test_data_files.gd — 개수·합·곡선 길이처럼 그 앱 코드가 기대는 모양
# 둘 다 통과해야 main에 푸시한다. 실행: tools/hot_data_check.sh <git 커밋>    예) tools/hot_data_check.sh <1.1 빌드 커밋>
set -euo pipefail
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
cd "$(dirname "$0")/.."
REF="${1:?usage: tools/hot_data_check.sh <git commit>}"
PREFIX=$(git rev-parse --show-prefix)
git rev-parse --verify -q "$REF^{commit}" > /dev/null || { echo "HOT_DATA_REJECT no commit $REF"; exit 1; }
OLD_P=$(git show "$REF:${PREFIX}src/net/ServerProtocol.gd" | grep -E '^const PROTOCOL' || true)
NEW_P=$(grep -E '^const PROTOCOL' src/net/ServerProtocol.gd)
if [ "$OLD_P" != "$NEW_P" ]; then
  echo "HOT_DATA_REJECT PROTOCOL changed since $REF ($OLD_P -> $NEW_P): the app cannot use this data, store update needed"
  exit 1
fi
if ! git cat-file -e "$REF:${PREFIX}tools/hot_data_check.gd" 2>/dev/null; then
  echo "HOT_DATA_REJECT the app at $REF has no data hot update (329)"
  exit 1
fi
[ -z "$(git status --porcelain -- data/)" ] \
  || echo "warning: data/ has uncommitted changes — checking the working tree, but the deploy sends what is committed"
WORK=$(mktemp -d)
cleanup() {
  git worktree remove --force "$WORK/wt" > /dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT
git worktree add --detach -q "$WORK/wt" "$REF"
APP="$WORK/wt/$PREFIX"
mkdir "$WORK/base"
cp "$APP"data/*.json "$WORK/base/"
cp data/*.json "$APP"data/
# 가져오기 캐시를 옮겨 둔다 (그 커밋 그림이 같으면 다시 가져오지 않는다)
[ -d .godot ] && cp -R .godot "$APP"
"$GODOT" --headless --path "$APP" --import > /dev/null 2>&1 || true
OUT=$("$GODOT" --headless --path "$APP" -s res://tools/hot_data_check.gd -- "$WORK/base" 2>&1) && CODE=0 || CODE=$?
echo "$OUT" | grep -E '^HOT_DATA_' || { echo "$OUT" | tail -20; echo "HOT_DATA_REJECT no result"; exit 1; }
[ "$CODE" -eq 0 ] || exit "$CODE"
if ! (cd "$APP" && GODOT="$GODOT" ./run_tests.sh -gselect=test_data_files > "$WORK/gut.log" 2>&1); then
  grep -a -E "Failed|FAILED|SCRIPT ERROR|expected" "$WORK/gut.log" | head -30
  echo "HOT_DATA_REJECT data tests at $REF fail with this data (tests/data/test_data_files.gd)"
  exit 1
fi
echo "HOT_DATA_TESTS ok (tests/data/test_data_files.gd at $REF)"
