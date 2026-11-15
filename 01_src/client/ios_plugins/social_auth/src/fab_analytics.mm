// iOS 앱 이용 분석 (구현사항 341 §3). 로그인·결제·평가와 같은 GDExtension(fab_social_auth)에 들어 있다 — iOS 확장은 정적
// 링크라 godot-cpp 를 가진 확장 둘을 한 앱에 넣으면 기호가 겹친다 (215 §4-1). 안드로이드 플러그인(337 §2)과 같은 이름:
// 엔진 싱글톤 FabAnalytics
//   logEvent(name, params) : FIRAnalytics logEventWithName:parameters: (값: 정수·실수 그대로, 불 1/0, 문자열, 그 밖은 문자열로)
//   isReady()              : Firebase 기본 앱(FIRApp defaultApp)이 있나
// Firebase(FirebaseAnalyticsCore, IDFA 없음)는 AdMob 내보내기가 만드는 SPM 패키지로 앱에 들어간다 (341 §2).
// 헤더 없이 ObjC 런타임(NSClassFromString + objc_msgSend)으로 부른다 (§9 판단 3) — Firebase 가 없는 앱도 그대로 돈다.
// 초기화는 등록 때 메인 스레드에서 [FIRApp configure] (클래스와 GoogleService-Info.plist 가 있을 때만). first_open 은 SDK 가 남긴다.
// 예외는 삼킨다 (분석 때문에 게임이 죽지 않는다). macOS 빌드는 비어 있다 (싱글톤 없음 → GDScript 는 기본 Analytics).

#include <TargetConditionals.h>

#if TARGET_OS_IOS
#import <Foundation/Foundation.h>
#import <objc/message.h>

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>

using namespace godot;

class FabAnalytics : public Object {
	GDCLASS(FabAnalytics, Object);

protected:
	static void _bind_methods();

public:
	void logEvent(const String &p_name, const Dictionary &p_params);
	bool isReady();
};

static FabAnalytics *fab_analytics_singleton = nullptr;

// objc_msgSend 는 꼴을 맞춰 불러야 한다 (반환·인자 꼴)
typedef id (*FabAnalyticsGetFn)(id, SEL);
typedef void (*FabAnalyticsVoidFn)(id, SEL);
typedef void (*FabAnalyticsLogFn)(id, SEL, NSString *, NSDictionary *);

static NSString *fab_analytics_ns(const String &s) {
	return [NSString stringWithUTF8String:s.utf8().get_data()];
}

static void fab_analytics_on_main(dispatch_block_t p_block) {
	if (NSThread.isMainThread) {
		p_block();
	} else {
		dispatch_async(dispatch_get_main_queue(), p_block);
	}
}

// [FIRApp defaultApp] — 클래스가 없거나 아직 설정 안 됐으면 nil
static id fab_analytics_default_app() {
	Class app = NSClassFromString(@"FIRApp");
	SEL sel = NSSelectorFromString(@"defaultApp");
	if (app == nil || ![app respondsToSelector:sel]) {
		return nil;
	}
	return ((FabAnalyticsGetFn)objc_msgSend)(app, sel);
}

// 메인 스레드에서 한 번: 클래스·plist 가 있고 기본 앱이 없으면 [FIRApp configure]
static void fab_analytics_configure() {
	@try {
		Class app = NSClassFromString(@"FIRApp");
		SEL configure = NSSelectorFromString(@"configure");
		if (app == nil || ![app respondsToSelector:configure]) {
			NSLog(@"FabAnalytics: no FIRApp class (built without Firebase) — analytics off");
			return;
		}
		if ([[NSBundle mainBundle] pathForResource:@"GoogleService-Info" ofType:@"plist"] == nil) {
			NSLog(@"FabAnalytics: no GoogleService-Info.plist in bundle — analytics off");
			return;
		}
		if (fab_analytics_default_app() == nil) {
			((FabAnalyticsVoidFn)objc_msgSend)(app, configure);
		}
		NSLog(@"FabAnalytics: Firebase %@", fab_analytics_default_app() != nil ? @"configured" : @"not configured");
	} @catch (NSException *e) {
		NSLog(@"FabAnalytics: configure failed: %@", e.reason);
	}
}

// Godot 값 → GA4 값 (안드로이드 337 §2와 같다: 불은 1/0 정수 — GA4에 불 값이 없다)
static id fab_analytics_value(const Variant &v) {
	switch (v.get_type()) {
		case Variant::INT:
			return [NSNumber numberWithLongLong:(int64_t)v];
		case Variant::FLOAT:
			return [NSNumber numberWithDouble:(double)v];
		case Variant::BOOL:
			return [NSNumber numberWithLongLong:(bool)v ? 1 : 0];
		default:
			return fab_analytics_ns(String(v));
	}
}

void FabAnalytics::_bind_methods() {
	ClassDB::bind_method(D_METHOD("logEvent", "name", "params"), &FabAnalytics::logEvent);
	ClassDB::bind_method(D_METHOD("isReady"), &FabAnalytics::isReady);
}

void FabAnalytics::logEvent(const String &p_name, const Dictionary &p_params) {
	// Godot 값은 부른 스레드에서 바꿔 두고, Firebase 는 메인 스레드에서 부른다
	NSString *name = fab_analytics_ns(p_name);
	NSMutableDictionary<NSString *, id> *params = [NSMutableDictionary dictionaryWithCapacity:p_params.size()];
	Array keys = p_params.keys();
	for (int64_t i = 0; i < keys.size(); i++) {
		const Variant &k = keys[i];
		params[fab_analytics_ns(String(k))] = fab_analytics_value(p_params[k]);
	}
	fab_analytics_on_main(^{
		@try {
			if (fab_analytics_default_app() == nil) {
				return; // 준비 안 됨 (Firebase 없음·plist 없음·설정 실패)
			}
			Class analytics = NSClassFromString(@"FIRAnalytics");
			SEL sel = NSSelectorFromString(@"logEventWithName:parameters:");
			if (analytics == nil || ![analytics respondsToSelector:sel]) {
				return;
			}
			((FabAnalyticsLogFn)objc_msgSend)(analytics, sel, name, params);
		} @catch (NSException *e) {
			NSLog(@"FabAnalytics: logEvent %@ failed: %@", name, e.reason);
		}
	});
}

bool FabAnalytics::isReady() {
	@try {
		return fab_analytics_default_app() != nil;
	} @catch (NSException *e) {
		return false;
	}
}

// fab_social_auth.mm 의 진입점이 부른다 (엔진 설정 중 — 메인 스레드)
void fab_analytics_register() {
	GDREGISTER_CLASS(FabAnalytics);
	fab_analytics_singleton = memnew(FabAnalytics);
	Engine::get_singleton()->register_singleton("FabAnalytics", fab_analytics_singleton);
	fab_analytics_on_main(^{
		fab_analytics_configure();
	});
}

void fab_analytics_unregister() {
	if (fab_analytics_singleton == nullptr) {
		return;
	}
	Engine::get_singleton()->unregister_singleton("FabAnalytics");
	FabAnalytics *obj = fab_analytics_singleton;
	fab_analytics_singleton = nullptr;
	memdelete(obj);
}

#endif // TARGET_OS_IOS
