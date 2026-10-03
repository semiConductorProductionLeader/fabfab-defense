#!/bin/bash
# 스토어 스크린샷 (구현사항 147 §4, 앱 스토어 270 §3): 언어마다 5장
# capture_match.gd를 창 모드로 세 번 띄운다 (전투 탭+판+타이틀 / 유닛 상세 / 상점). 실제 프로필은 건드리지 않는다.
# 사용: tools/store_screens.sh [ko en ja]        → 플레이 1080×1920 → 01_src/store/screens/<lang>/ (기본, 전과 같다)
#       tools/store_screens.sh --ios [ko en ja]  → 앱 스토어 아이폰 6.5" 1242×2688 → 01_src/store/screens_ios/iphone/<lang>/
#                                                   아이패드 13" 2064×2752 → 01_src/store/screens_ios/ipad/<lang>/
# 환경 변수 (--ios가 쓰는 것, 따로도 쓸 수 있다):
#   SIZE=WxH    캡처 창 크기 (기본 1080x1920). 다르면 capture_match.gd --window=WxH (화면보다 큰 창은 테두리 없이)
#   PAD_TO=WxH  캡처를 가운데 두고 양옆을 흐린 같은 그림으로 채워 이 크기로 (tools/art/pad_screen.py — 아이패드)
#   DEST=<폴더> 결과 폴더 (기본 01_src/store/screens)
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${1:-}" = "--ios" ]; then
	shift
	IOS="$(cd .. && pwd)/store/screens_ios"
	SIZE=1242x2688 PAD_TO="" DEST="$IOS/iphone" "$0" "$@"
	# 아이패드(3:4): 게임은 9:16을 높이에 맞추고 좌우 여백(keep_width) → 9:16 1548×2752로 찍고 양옆을 채워 2064×2752
	SIZE=1548x2752 PAD_TO=2064x2752 DEST="$IOS/ipad" "$0" "$@"
	exit 0
fi
GODOT="${GODOT:-$(ls -d /Applications/Godot*.app | head -1)/Contents/MacOS/Godot}"
SIZE="${SIZE:-1080x1920}"
PAD_TO="${PAD_TO:-}"
DEST="${DEST:-$(cd .. && pwd)/store/screens}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
LANGS=("$@")
[ ${#LANGS[@]} -eq 0 ] && LANGS=(ko en ja)
WIN=()
[ "$SIZE" != "1080x1920" ] && WIN=(--window="$SIZE")
cap() {  # cap <폴더> <추가 인자...>
	local out="$TMP/$1"; shift
	"$GODOT" --path . --resolution 1080x1920 -s tools/capture_match.gd -- --out="$out" --no-guide ${WIN[@]+"${WIN[@]}"} "$@" >/dev/null 2>&1
}
put() {  # put <캡처> <결과>: 크기 확인 뒤 (PAD_TO면 채워서) 복사
	local want="${PAD_TO:-$SIZE}"
	if [ -n "$PAD_TO" ]; then
		python3 tools/art/pad_screen.py "$1" "$2" "$PAD_TO"
	else
		cp "$1" "$2"
	fi
	local got
	got="$(python3 -c 'import sys; from PIL import Image; w, h = Image.open(sys.argv[1]).size; print(f"{w}x{h}")' "$2")"
	if [ "$got" != "$want" ]; then
		echo "크기가 다르다: $2 = $got (원하는 것 $want)" >&2
		exit 1
	fi
}
for L in "${LANGS[@]}"; do
	cap "$L-battle" --locale="$L" --fake-coop --tab=2
	cap "$L-detail" --locale="$L" --tab=1 --detail=gaming_pc
	cap "$L-shop" --locale="$L" --tab=0
	mkdir -p "$DEST/$L"
	put "$TMP/$L-battle/title.png" "$DEST/$L/01_title.png"
	put "$TMP/$L-battle/lobby.png" "$DEST/$L/02_coop.png"
	put "$TMP/$L-battle/match_b.png" "$DEST/$L/03_match.png"
	put "$TMP/$L-detail/lobby.png" "$DEST/$L/04_unit.png"
	put "$TMP/$L-shop/lobby.png" "$DEST/$L/05_shop.png"
	echo "$L → $DEST/$L"
done
