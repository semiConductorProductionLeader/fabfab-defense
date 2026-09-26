#!/bin/bash
# 플레이스토어 업로드 키를 만든다 (구현사항 147 §2). 01_src/signing/ 에 키와 비밀번호를 둔다 (.gitignore — 커밋되지 않는다).
# 구글이 Play 앱 서명으로 앱 서명 키를 맡으므로, 이 키를 잃어도 Play Console에서 업로드 키를 재설정할 수 있다. 그래도 백업해 둔다.
# 사용: tools/make_upload_key.sh   (이미 있으면 덮어쓰지 않고 멈춘다)
set -euo pipefail
DIR="$(cd "$(dirname "$0")/../.." && pwd)/signing"
KS="$DIR/upload.keystore"
ENV="$DIR/upload.env"
JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/corretto-17.0.11/Contents/Home}"
KEYTOOL="$JAVA_HOME/bin/keytool"
[ -x "$KEYTOOL" ] || KEYTOOL="keytool"
if [ -e "$KS" ] || [ -e "$ENV" ]; then
	echo "이미 있다: $KS / $ENV — 덮어쓰지 않는다" >&2
	exit 1
fi
mkdir -p "$DIR"
chmod 700 "$DIR"
PASS="$(openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c 32)"
"$KEYTOOL" -genkeypair -keystore "$KS" -storetype PKCS12 -alias upload -keyalg RSA -keysize 4096 -validity 10000 \
	-storepass "$PASS" -keypass "$PASS" -dname "CN=FabFab Defense, O=factoryjam" >/dev/null
chmod 600 "$KS"
umask 177
cat > "$ENV" <<ENVEOF
FAB_KEY_ALIAS="upload"
FAB_KEY_PASS="$PASS"
ENVEOF
echo "업로드 키: $KS"
echo "비밀번호:  $ENV (권한 600) — 둘 다 안전한 곳에 백업할 것"
