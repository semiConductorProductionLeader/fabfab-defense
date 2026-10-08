#!/bin/bash
# 플레이스토어용 서명된 AAB를 만든다 (구현사항 147 §3).
# 사용: tools/build_release.sh [--bump]
#   project.godot의 내보낸 앱 서버 주소(fabdefense/network/server_url.template)가 비면 멈춘다 (238 §7, 25 §6)
#   --bump  올리기 전 버전 코드를 1 늘린다 (Android·Android Emulator·Android Release 프리셋 모두)
# 업로드 키는 tools/make_upload_key.sh 로 먼저 만든다. 키·비밀번호는 환경 변수로만 Godot에 넘긴다 (저장소에 비밀 없음).
set -euo pipefail
cd "$(dirname "$0")/.."
# 서버 주소 없이 출시 빌드 금지 (238 §7): 비면 가짜 결제·가짜 매칭·계정 없음이 된다. 일부러 오프라인이면 ALLOW_NO_SERVER=1
URL="$(sed -n 's/^network\/server_url\.template="\(.*\)"$/\1/p' project.godot)"
if [ -z "$URL" ] && [ "${ALLOW_NO_SERVER:-}" != "1" ]; then
	echo "project.godot의 fabdefense/network/server_url.template이 비었다 — wss://<도메인>/ws를 넣고 빌드한다 (238 §7, 01_src/deploy/README.md)" >&2
	exit 1
fi
echo "서버 주소: ${URL:-(없음, ALLOW_NO_SERVER=1)}"
GODOT="${GODOT:-$(ls -d /Applications/Godot*.app | head -1)/Contents/MacOS/Godot}"
SIGN_DIR="$(cd .. && pwd)/signing"
ENV="$SIGN_DIR/upload.env"
PRESET="Android Release"
if [ ! -f "$ENV" ]; then
	echo "업로드 키가 없다 — 먼저 tools/make_upload_key.sh" >&2
	exit 1
fi
# shellcheck disable=SC1090
source "$ENV"
if [ "${1:-}" = "--bump" ]; then
	python3 - <<'PY'
import re
p = "export_presets.cfg"
s = open(p, encoding="utf-8").read()
codes = [int(c) for c in re.findall(r"^version/code=(\d+)$", s, re.M)]
n = max(codes) + 1
s = re.sub(r"^version/code=\d+$", "version/code=%d" % n, s, flags=re.M)
open(p, "w", encoding="utf-8").write(s)
print("버전 코드 →", n)
PY
fi
REL_OPTS="$(awk -v want="$PRESET" '
	/^\[preset\.[0-9]+\]$/ { cur=""; sec=$0; sub(/\]$/, ".options]", sec); next }
	/^name=/ { if ($0 == "name=\"" want "\"") target=sec }
	/^\[preset\.[0-9]+\.options\]$/ { cur=$0; next }
	/^\[/ { cur="" }
	cur != "" && cur == target { print }
' export_presets.cfg)"
CODE="$(printf '%s\n' "$REL_OPTS" | sed -n 's/^version\/code=//p')"
NAME="$(printf '%s\n' "$REL_OPTS" | sed -n 's/^version\/name="\(.*\)"$/\1/p')"
if [ -z "$CODE" ] || [ -z "$NAME" ]; then
	echo "\"$PRESET\" 프리셋의 버전을 못 읽었다 (export_presets.cfg 확인)" >&2
	exit 1
fi
OUT="build/android/fabdefense-$NAME-$CODE.aab"
mkdir -p build/android/old
touch build/.gdignore
# 전에 만든 AAB는 old/로 (쌓아 두지 않는다). old/는 최근 3개만 남긴다
for f in build/android/fabdefense-*.aab; do
	[ -e "$f" ] && [ "$f" != "$OUT" ] && mv "$f" build/android/old/
done
ls -1t build/android/old/fabdefense-*.aab 2>/dev/null | tail -n +4 | while read -r f; do rm -f "$f"; done
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$SIGN_DIR/upload.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$FAB_KEY_ALIAS"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$FAB_KEY_PASS"
INSTALL=()
[ -d android/build ] || INSTALL=(--install-android-build-template)
rm -f dev_server.txt  # 개발 주소가 출시판에 들어가지 않게 (25 §6)
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
tools/write_build_info.sh
"$GODOT" --headless --path . ${INSTALL[@]+"${INSTALL[@]}"} --export-release "$PRESET" "$OUT"
JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/corretto-17.0.11/Contents/Home}"
# `a | grep && echo`는 set -e가 실패를 무시하므로 if로 막는다 (서명 안 된 AAB를 성공으로 끝내지 않게)
VERIFY="$("$JAVA_HOME/bin/jarsigner" -verify "$OUT" 2>&1 || true)"
if ! grep -q "jar verified" <<<"$VERIFY"; then
	echo "서명 확인 실패: $OUT 가 업로드 키로 서명되지 않았다" >&2
	exit 1
fi
echo "서명 확인: jar verified (자체 서명 인증서 경고는 업로드 키라 정상)"
ls -la "$OUT"
echo "버전 $NAME ($CODE) → $OUT"
