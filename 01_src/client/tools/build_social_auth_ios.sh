#!/bin/bash
# iOS 로그인·결제·스토어 평가·앱 이용 분석·로컬 알림 GDExtension을 다시 만든다 (구현사항 201 §3, 215 §4, 313 §4, 341 §3, 343 §5-2).
# 결과: addons/fab_social_auth_ios/bin/fab_social_auth.ios.template_{debug,release}.xcframework (저장소에 넣는다)
#   각 xcframework = 우리 코드(로그인·결제·평가·분석·알림 .mm) + Swift(StoreKit 2·평가 창·알림) + godot-cpp 를 합친 정적 라이브러리 하나 (iOS arm64 기기).
#   Swift 런타임은 앱이 링크한다 (Godot 내보내기 Xcode 프로젝트의 dummy.swift + Swift 오브젝트의 자동 링크).
#      addons/fab_social_auth_ios/bin/fab_social_auth.macos.template_{debug,release}.framework
#   macOS(universal)는 빈 확장이다 — 싱글톤을 등록하지 않는다. 편집기·테스트가 오류 없이 읽게 둔다.
# 필요: Xcode, python3 (scons는 ios_plugins/social_auth/.venv 에 받는다), git, 로컬 Godot (API 덤프용)
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
GODOT_CPP_REF="10.0.0-stable"  # Godot 4.3~4.7 지원 (api 파일은 로컬 엔진에서 뽑는다)
SRC="ios_plugins/social_auth"
OUT="addons/fab_social_auth_ios/bin"
JOBS="$(sysctl -n hw.ncpu)"
IOS_MIN="15.0"  # StoreKit 2 (export_presets.cfg 의 iOS min_ios_version 과 같게)

# godot-cpp (저장소에 넣지 않는다, .gitignore)
if [ ! -d "$SRC/godot-cpp/.git" ]; then
	git clone -q --depth 1 --branch "$GODOT_CPP_REF" https://github.com/godotengine/godot-cpp "$SRC/godot-cpp"
fi

# scons (가상환경)
if [ ! -x "$SRC/.venv/bin/scons" ]; then
	python3 -m venv "$SRC/.venv"
	"$SRC/.venv/bin/pip" install -q scons
fi

# 바인딩은 지금 쓰는 엔진의 API로 만든다
(cd "$SRC" && "$GODOT" --headless --dump-extension-api >/dev/null 2>&1)
[ -f "$SRC/extension_api.json" ] || { echo "extension_api.json 덤프 실패" >&2; exit 1; }

# Swift (StoreKit 2 + 평가 창 + 로컬 알림): 정적 라이브러리 + ObjC 헤더 (모듈 하나 FabStoreKit). fab_billing.mm·fab_review.mm·fab_notify.mm 이 헤더를 읽으므로 scons 보다 먼저.
# 디버그·릴리스가 같은 것을 쓴다 (-O). -swift-version 5: Swift 6 엄격 동시성 오류를 피한다.
build_swift() {
	local sdk
	sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
	mkdir -p "$SRC/build/swift"
	xcrun swiftc -target "arm64-apple-ios$IOS_MIN" -sdk "$sdk" \
		-parse-as-library -static -emit-library -module-name FabStoreKit \
		-emit-objc-header -emit-objc-header-path "$SRC/build/swift/FabStoreKit-Swift.h" \
		-swift-version 5 -O \
		-o "$SRC/build/swift/libFabStoreKit.a" "$SRC/src/FabStoreKit.swift" "$SRC/src/FabReviewKit.swift" "$SRC/src/FabNotifyKit.swift"
}

# 처음부터 다시 (바인딩은 build_profile.json 의 클래스만 만든다 — 라이브러리 크기를 줄인다)
rm -rf "$SRC/godot-cpp/gen" "$SRC/godot-cpp/bin" "$SRC/build" "$SRC"/src/*.o "$SRC"/src/*.os "$SRC"/.sconsign*.dblite
rm -rf "$OUT"/*.xcframework "$OUT"/*.framework
mkdir -p "$OUT" "$SRC/build"
build_swift
for TARGET in template_debug template_release; do
	(cd "$SRC" && .venv/bin/scons -j"$JOBS" platform=ios arch=arm64 ios_min_version="$IOS_MIN" \
		target="$TARGET" custom_api_file=extension_api.json build_profile=build_profile.json)
	MERGED="$SRC/build/fab_social_auth.ios.$TARGET.a"
	rm -f "$MERGED"
	libtool -static -o "$MERGED" \
		"$SRC/build/libfab_social_auth.ios.$TARGET.a" \
		"$SRC/build/swift/libFabStoreKit.a" \
		"$SRC/godot-cpp/bin/libgodot-cpp.ios.$TARGET.arm64.a"
	rm -rf "$OUT/fab_social_auth.ios.$TARGET.xcframework"
	xcodebuild -create-xcframework -library "$MERGED" \
		-output "$OUT/fab_social_auth.ios.$TARGET.xcframework" >/dev/null
	# macOS 빈 확장 (SConstruct 가 $OUT 에 framework 로 바로 만든다)
	(cd "$SRC" && .venv/bin/scons -j"$JOBS" platform=macos arch=universal \
		target="$TARGET" custom_api_file=extension_api.json build_profile=build_profile.json)
done
ls -la "$OUT"
