#!/bin/bash
# 플레이스토어 스크린샷 (구현사항 147 §4): 언어마다 1080×1920 5장 → 01_src/store/screens/<lang>/
# capture_match.gd를 창 모드로 세 번 띄운다 (전투 탭+판+타이틀 / 유닛 상세 / 상점). 실제 프로필은 건드리지 않는다.
# 사용: tools/store_screens.sh [ko en ja]
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(ls -d /Applications/Godot*.app | head -1)/Contents/MacOS/Godot}"
DEST="$(cd .. && pwd)/store/screens"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
LANGS=("$@")
[ ${#LANGS[@]} -eq 0 ] && LANGS=(ko en ja)
cap() {  # cap <폴더> <추가 인자...>
	local out="$TMP/$1"; shift
	"$GODOT" --path . --resolution 1080x1920 -s tools/capture_match.gd -- --out="$out" --no-guide "$@" >/dev/null 2>&1
}
for L in "${LANGS[@]}"; do
	cap "$L-battle" --locale="$L" --fake-coop --tab=2
	cap "$L-detail" --locale="$L" --tab=1 --detail=gaming_pc
	cap "$L-shop" --locale="$L" --tab=0
	mkdir -p "$DEST/$L"
	cp "$TMP/$L-battle/title.png" "$DEST/$L/01_title.png"
	cp "$TMP/$L-battle/lobby.png" "$DEST/$L/02_coop.png"
	cp "$TMP/$L-battle/match_b.png" "$DEST/$L/03_match.png"
	cp "$TMP/$L-detail/lobby.png" "$DEST/$L/04_unit.png"
	cp "$TMP/$L-shop/lobby.png" "$DEST/$L/05_shop.png"
	echo "$L → $DEST/$L"
done
