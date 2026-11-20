// iOS 로컬 알림 (구현사항 343 §5-2). 로그인·결제·평가·분석과 같은 GDExtension(fab_social_auth)에 들어 있다 — iOS 확장은 정적
// 링크라 godot-cpp 를 가진 확장 둘을 한 앱에 넣으면 기호가 겹친다 (215 §4-1). 안드로이드 플러그인(343 §5-1)과 같은 이름:
// 엔진 싱글톤 FabNotify
//   requestPermission()              : 알림 권한 요청 → 신호 permission_result(granted)
//   schedule(id, at_unix, title, body) : at_unix(유닉스 초)에 알림 하나 (지났으면 건너뜀), 식별자 fab_<id>
//   cancelAll()                      : 예약·떠 있는 알림 모두 지우기 + 앱 배지 0
// UserNotifications 는 Swift 쪽(FabNotifyKit.swift, FabStoreKit 모듈)이 부른다. 메인 스레드에서 부른다.
// 신호는 Godot 메인 스레드에서 (call_deferred). macOS 빌드는 비어 있다 (싱글톤 없음 → GDScript 는 기본 NotifyService).

#include <TargetConditionals.h>

#if TARGET_OS_IOS
#import <Foundation/Foundation.h>
#import <UserNotifications/UserNotifications.h>
// swiftc -emit-objc-header 가 만든 헤더 (build/swift/, tools/build_social_auth_ios.sh 가 먼저 만든다)
#import "FabStoreKit-Swift.h"

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/variant/string.hpp>

using namespace godot;

__asm__(".linker_option \"-framework\", \"UserNotifications\"");

class FabNotify : public Object {
	GDCLASS(FabNotify, Object);

protected:
	static void _bind_methods();

public:
	void requestPermission();
	void schedule(int64_t p_id, int64_t p_at_unix, const String &p_title, const String &p_body);
	void cancelAll();
};

static FabNotify *fab_notify_singleton = nullptr;

static NSString *fab_notify_ns(const String &s) {
	return [NSString stringWithUTF8String:s.utf8().get_data()];
}

static void fab_notify_on_main(dispatch_block_t p_block) {
	if (NSThread.isMainThread) {
		p_block();
	} else {
		dispatch_async(dispatch_get_main_queue(), p_block);
	}
}

void FabNotify::_bind_methods() {
	ClassDB::bind_method(D_METHOD("requestPermission"), &FabNotify::requestPermission);
	ClassDB::bind_method(D_METHOD("schedule", "id", "at_unix", "title", "body"), &FabNotify::schedule);
	ClassDB::bind_method(D_METHOD("cancelAll"), &FabNotify::cancelAll);
	ADD_SIGNAL(MethodInfo("permission_result", PropertyInfo(Variant::BOOL, "granted")));
}

void FabNotify::requestPermission() {
	fab_notify_on_main(^{
		[FabNotifyKit requestPermission:^(BOOL granted) {
			if (fab_notify_singleton != nullptr) {
				fab_notify_singleton->call_deferred("emit_signal", "permission_result", (bool)granted);
			}
		}];
	});
}

void FabNotify::schedule(int64_t p_id, int64_t p_at_unix, const String &p_title, const String &p_body) {
	NSInteger ident = (NSInteger)p_id;
	int64_t at = p_at_unix;
	NSString *title = fab_notify_ns(p_title);
	NSString *body = fab_notify_ns(p_body);
	fab_notify_on_main(^{
		[FabNotifyKit schedule:ident at:at title:title body:body];
	});
}

void FabNotify::cancelAll() {
	fab_notify_on_main(^{
		[FabNotifyKit cancelAll];
	});
}

// fab_social_auth.mm 의 진입점이 부른다
void fab_notify_register() {
	GDREGISTER_CLASS(FabNotify);
	fab_notify_singleton = memnew(FabNotify);
	Engine::get_singleton()->register_singleton("FabNotify", fab_notify_singleton);
}

void fab_notify_unregister() {
	if (fab_notify_singleton == nullptr) {
		return;
	}
	Engine::get_singleton()->unregister_singleton("FabNotify");
	FabNotify *obj = fab_notify_singleton;
	fab_notify_singleton = nullptr;
	memdelete(obj);
}

#endif // TARGET_OS_IOS
