// iOS 결제 (StoreKit 2, 구현사항 215 §4). 로그인과 같은 GDExtension(fab_social_auth)에 들어 있다 — iOS 확장은 정적
// 링크라 godot-cpp 를 가진 확장 둘을 한 앱에 넣으면 기호가 겹친다 (215 §4-1). 안드로이드 플러그인(215 §5)과 같은 모양:
// 엔진 싱글톤 FabBilling
//   start(store_ids, consumable_ids)          : 거래 알림 듣기 + 상품 정보 + 끝나지 않은 거래 찾기
//   purchase(store_id)                         : 결제 창
//   finish(store_id, receipt, consumable)      : 서버 지급 뒤에만 — transaction.finish()
//   restore()                                  : AppStore.sync() 뒤 가진 것 + 끝나지 않은 것
// 신호: products_loaded(json), purchase_done(store_id, ok, receipt, code), unfinished_found(store_id, receipt).
// StoreKit 2 는 Swift 전용이라 FabStoreKit.swift (swiftc 정적 라이브러리)가 부르고, 여기는 Godot 클래스로 감싼다.
// 신호는 Godot 메인 스레드에서 (call_deferred). macOS 빌드는 비어 있다 (싱글톤 없음 → GDScript 는 가짜 결제).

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
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

using namespace godot;

// StoreKit 자동 링크 (201 §4와 같은 방식). Swift 오브젝트도 LC_LINKER_OPTION 으로 부르지만 명시해 둔다.
__asm__(".linker_option \"-framework\", \"StoreKit\"");

class FabBilling : public Object {
	GDCLASS(FabBilling, Object);

protected:
	static void _bind_methods();

public:
	void start(const PackedStringArray &p_store_ids, const PackedStringArray &p_consumable_ids);
	void purchase(const String &p_store_id);
	void finish(const String &p_store_id, const String &p_receipt, bool p_consumable);
	void restore();
};

static FabBilling *fab_billing_singleton = nullptr;
static FabStoreKit *fab_store = nil; // 메인 스레드에서만 만든다·부른다 (Swift 쪽이 메인 액터)

static NSString *fab_billing_ns(const String &s) {
	return [NSString stringWithUTF8String:s.utf8().get_data()];
}

static String fab_billing_str(NSString *s) {
	return String::utf8(s ? s.UTF8String : "");
}

static NSArray<NSString *> *fab_billing_array(const PackedStringArray &p_list) {
	NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:p_list.size()];
	for (int64_t i = 0; i < p_list.size(); i++) {
		[out addObject:fab_billing_ns(p_list[i])];
	}
	return out;
}

// 메인 큐에서 부른다 (Godot iOS 는 보통 이미 메인 스레드다)
static void fab_billing_on_main(dispatch_block_t p_block) {
	if (NSThread.isMainThread) {
		p_block();
	} else {
		dispatch_async(dispatch_get_main_queue(), p_block);
	}
}

// 메인 스레드에서 한 번 만들고 결과 블록을 싱글톤 신호로 잇는다
static FabStoreKit *fab_billing_store() {
	if (fab_store != nil) {
		return fab_store;
	}
	FabStoreKit *store = [[FabStoreKit alloc] init];
	store.onProducts = ^(NSString *json) {
		if (fab_billing_singleton != nullptr) {
			fab_billing_singleton->call_deferred("emit_signal", "products_loaded", fab_billing_str(json));
		}
	};
	store.onPurchase = ^(NSString *storeId, BOOL ok, NSString *receipt, NSString *code) {
		if (fab_billing_singleton != nullptr) {
			fab_billing_singleton->call_deferred("emit_signal", "purchase_done", fab_billing_str(storeId), (bool)ok,
					fab_billing_str(receipt), fab_billing_str(code));
		}
	};
	store.onUnfinished = ^(NSString *storeId, NSString *receipt) {
		if (fab_billing_singleton != nullptr) {
			fab_billing_singleton->call_deferred("emit_signal", "unfinished_found", fab_billing_str(storeId),
					fab_billing_str(receipt));
		}
	};
	fab_store = store;
	return store;
}

void FabBilling::_bind_methods() {
	ClassDB::bind_method(D_METHOD("start", "store_ids", "consumable_ids"), &FabBilling::start);
	ClassDB::bind_method(D_METHOD("purchase", "store_id"), &FabBilling::purchase);
	ClassDB::bind_method(D_METHOD("finish", "store_id", "receipt", "consumable"), &FabBilling::finish);
	ClassDB::bind_method(D_METHOD("restore"), &FabBilling::restore);
	ADD_SIGNAL(MethodInfo("products_loaded", PropertyInfo(Variant::STRING, "json")));
	ADD_SIGNAL(MethodInfo("purchase_done",
			PropertyInfo(Variant::STRING, "store_id"),
			PropertyInfo(Variant::BOOL, "ok"),
			PropertyInfo(Variant::STRING, "receipt"),
			PropertyInfo(Variant::STRING, "code")));
	ADD_SIGNAL(MethodInfo("unfinished_found",
			PropertyInfo(Variant::STRING, "store_id"),
			PropertyInfo(Variant::STRING, "receipt")));
}

void FabBilling::start(const PackedStringArray &p_store_ids, const PackedStringArray &p_consumable_ids) {
	NSArray<NSString *> *ids = fab_billing_array(p_store_ids);
	NSArray<NSString *> *consumables = fab_billing_array(p_consumable_ids);
	fab_billing_on_main(^{
		[fab_billing_store() start:ids consumables:consumables];
	});
}

void FabBilling::purchase(const String &p_store_id) {
	NSString *storeId = fab_billing_ns(p_store_id);
	fab_billing_on_main(^{
		[fab_billing_store() purchase:storeId];
	});
}

void FabBilling::finish(const String &p_store_id, const String &p_receipt, bool p_consumable) {
	NSString *storeId = fab_billing_ns(p_store_id);
	NSString *receipt = fab_billing_ns(p_receipt);
	BOOL consumable = p_consumable ? YES : NO;
	fab_billing_on_main(^{
		[fab_billing_store() finish:storeId receipt:receipt consumable:consumable];
	});
}

void FabBilling::restore() {
	fab_billing_on_main(^{
		[fab_billing_store() restore];
	});
}

// fab_social_auth.mm 의 초기화·정리에서 부른다 (MODULE_INITIALIZATION_LEVEL_SCENE)
void fab_billing_register() {
	GDREGISTER_CLASS(FabBilling);
	fab_billing_singleton = memnew(FabBilling);
	Engine::get_singleton()->register_singleton("FabBilling", fab_billing_singleton);
}

void fab_billing_unregister() {
	if (fab_billing_singleton == nullptr) {
		return;
	}
	Engine::get_singleton()->unregister_singleton("FabBilling");
	FabBilling *obj = fab_billing_singleton;
	fab_billing_singleton = nullptr; // 늦게 온 StoreKit 결과는 버린다
	memdelete(obj);
}

#endif // TARGET_OS_IOS
