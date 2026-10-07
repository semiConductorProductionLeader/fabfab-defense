// iOS 스토어 평가 (구현사항 313 §4). 로그인·결제와 같은 GDExtension(fab_social_auth)에 들어 있다 — iOS 확장은 정적
// 링크라 godot-cpp 를 가진 확장 둘을 한 앱에 넣으면 기호가 겹친다 (215 §4-1). 안드로이드 플러그인(313 §5)과 같은 이름:
// 엔진 싱글톤 FabReview
//   requestReview() : OS 앱 안 평가 창 요청 (iOS 16+ AppStore.requestReview, 15 는 SKStoreReviewController).
// 띄울지는 iOS 가 정하고 결과를 주지 않는다 → 신호 없음 (안드로이드의 review_done 은 여기 없다; GDScript 는 있을 때만 연결).
// Swift 쪽(FabReviewKit.swift, FabStoreKit 모듈)이 부른다. 메인 스레드에서 부른다. macOS 빌드는 비어 있다.

#include <TargetConditionals.h>

#if TARGET_OS_IOS
#import <Foundation/Foundation.h>
#import <StoreKit/StoreKit.h>
// swiftc -emit-objc-header 가 만든 헤더 (build/swift/, tools/build_social_auth_ios.sh 가 먼저 만든다)
#import "FabStoreKit-Swift.h"

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>

using namespace godot;

__asm__(".linker_option \"-framework\", \"StoreKit\"");

class FabReview : public Object {
	GDCLASS(FabReview, Object);

protected:
	static void _bind_methods();

public:
	void requestReview();
};

static FabReview *fab_review_singleton = nullptr;

void FabReview::_bind_methods() {
	ClassDB::bind_method(D_METHOD("requestReview"), &FabReview::requestReview);
}

void FabReview::requestReview() {
	dispatch_block_t run = ^{
		[FabReviewKit requestReview];
	};
	if (NSThread.isMainThread) {
		run();
	} else {
		dispatch_async(dispatch_get_main_queue(), run);
	}
}

// fab_social_auth.mm 의 진입점이 부른다
void fab_review_register() {
	GDREGISTER_CLASS(FabReview);
	fab_review_singleton = memnew(FabReview);
	Engine::get_singleton()->register_singleton("FabReview", fab_review_singleton);
}

void fab_review_unregister() {
	if (fab_review_singleton == nullptr) {
		return;
	}
	Engine::get_singleton()->unregister_singleton("FabReview");
	FabReview *obj = fab_review_singleton;
	fab_review_singleton = nullptr;
	memdelete(obj);
}

#endif // TARGET_OS_IOS
