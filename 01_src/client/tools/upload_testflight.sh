#!/bin/bash
# TestFlight에 올린다 (정식 빌드, 운영 서버 project.godot server_url.template). 폰이 맥에서 멀리 있어도 TestFlight 앱으로 설치.
# 사용: tools/upload_testflight.sh            → 심사 제출에도 쓸 수 있는 빌드 (TestFlight 내부 테스트도 된다)
#       INTERNAL_ONLY=1 tools/upload_testflight.sh → TestFlight 내부 테스트 전용 (App Store 버전에 붙일 수 없다)
# 필요: App Store Connect API 키 (관리자) ~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8 — 내용은 열지 않고 경로만 넘긴다.
#   ASC_KEY_ID·ASC_ISSUER_ID로 바꿀 수 있다. 빌드 번호는 App Store Connect가 올려 준다 (manageAppVersionAndBuildNumber).
# Godot 내보내기의 아카이브 단계는 서명 설정 충돌로 실패하지만 Xcode 프로젝트는 남는다 → 자동 서명으로 직접 아카이브한다.
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
TEAM=DSA4DYT4R4
KEY_ID="${ASC_KEY_ID:-Q6775K4M2W}"
ISSUER="${ASC_ISSUER_ID:-e190feef-090b-41aa-9993-67388c0d7622}"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_$KEY_ID.p8"
OUT=build/ios_store
[ -f "$KEY" ] || { echo "API 키가 없다: $KEY"; exit 1; }

rm -rf "$OUT" && mkdir -p "$OUT"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
# 에디터용 dev_server.txt는 정식 빌드가 읽지 않지만 묶음에 넣지 않게 치워 둔다
held=""
if [ -f dev_server.txt ]; then
	held=$(mktemp)
	mv dev_server.txt "$held"
fi
trap 'if [ -n "$held" ]; then mv "$held" dev_server.txt; fi' EXIT
tools/write_build_info.sh
"$GODOT" --headless --path . --export-release "iOS" "$OUT/fabdefense.ipa" > "$OUT/export.log" 2>&1 || true
[ -d "$OUT/fabdefense.xcodeproj" ] || { echo "Xcode 프로젝트가 안 만들어졌다 ($OUT/export.log)"; exit 1; }

echo "아카이브…"
xcodebuild -project "$OUT/fabdefense.xcodeproj" -scheme fabdefense -configuration Release \
	-destination 'generic/platform=iOS' -archivePath "$OUT/fabdefense.xcarchive" -allowProvisioningUpdates \
	-authenticationKeyPath "$KEY" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER" \
	CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM=$TEAM \
	archive > "$OUT/archive.log" 2>&1 || { tail -20 "$OUT/archive.log"; exit 1; }

cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>teamID</key><string>$TEAM</string>
<key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><true/>
<key>testFlightInternalTestingOnly</key><$( [ "${INTERNAL_ONLY:-0}" = 1 ] && echo true || echo false )/>
</dict></plist>
EOF

echo "업로드…"
xcodebuild -exportArchive -archivePath "$OUT/fabdefense.xcarchive" -exportOptionsPlist "$OUT/ExportOptions.plist" \
	-exportPath "$OUT/upload" -allowProvisioningUpdates \
	-authenticationKeyPath "$KEY" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER" \
	> "$OUT/upload.log" 2>&1 || { grep -v '^\s*$' "$OUT/upload.log" | tail -15; exit 1; }
grep -E "Upload succeeded|EXPORT SUCCEEDED" "$OUT/upload.log"
echo "TestFlight 처리 10~30분 뒤 폰의 TestFlight 앱에서 설치"
