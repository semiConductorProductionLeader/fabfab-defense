// iOS 로그인 GDExtension (구현사항 201 §3). 안드로이드 플러그인(187 §2)과 같은 모양:
// 엔진 싱글톤 FabSocialAuth, 신호 sign_in_done(ok, token, code, auth_code), 코드 CANCELLED / BUSY / SIGN_IN_FAILED.
//   auth_code: 애플 인가 코드 (244 §2 — 서버가 리프레시 토큰으로 바꿔 두고 계정 삭제 때 폐기). 구글·실패는 "". 로그에 적지 않는다.
//   signInApple(nonce)            : Sign in with Apple (ASAuthorizationAppleIDProvider), nonce 원문 그대로.
//   signInGoogle(clientId, nonce) : ASWebAuthenticationSession + PKCE(S256) 로 구글 OIDC ID 토큰 (비밀값 없음).
// 한 번에 하나만 연다. 신호는 호출마다 한 번, Godot 메인 스레드에서 (call_deferred).
// macOS 빌드는 빈 확장이다 (편집기·테스트가 오류 없이 읽게): 싱글톤을 등록하지 않아 GDScript는 가짜 로그인을 쓴다.
// 이 확장은 결제 싱글톤 FabBilling(fab_billing.mm, 구현사항 215 §4)·스토어 평가 싱글톤 FabReview(fab_review.mm, 313 §4)·
// 앱 이용 분석 싱글톤 FabAnalytics(fab_analytics.mm, 341 §3)도 함께 등록한다 — iOS 확장은 정적 링크라 godot-cpp 를 하나만 두려고 한 확장에 넣었다. 진입점(fab_social_auth_init)과 등록은 이 파일에 있다.

#include <TargetConditionals.h>

#if TARGET_OS_IOS
#import <AuthenticationServices/AuthenticationServices.h>
#import <CommonCrypto/CommonDigest.h>
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <UIKit/UIKit.h>
#endif

#include <gdextension_interface.h>

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/string.hpp>

using namespace godot;

#if TARGET_OS_IOS

// 시스템 프레임워크 자동 링크: 오브젝트에 LC_LINKER_OPTION 을 넣는다 (정적 라이브러리라 내보낸 Xcode 프로젝트가
// 따로 링크 설정을 할 필요가 없다). Godot 앱이 이미 링크하는 것도 있지만 명시해 둔다.
__asm__(".linker_option \"-framework\", \"AuthenticationServices\"");
__asm__(".linker_option \"-framework\", \"Security\"");
__asm__(".linker_option \"-framework\", \"UIKit\"");
__asm__(".linker_option \"-framework\", \"Foundation\"");

typedef void (^FabDoneBlock)(BOOL ok, NSString *token, NSString *code, NSString *authCode);

static NSString *const kCancelled = @"CANCELLED";
static NSString *const kBusy = @"BUSY";
static NSString *const kFailed = @"SIGN_IN_FAILED";
static NSString *const kGoogleAuthUrl = @"https://accounts.google.com/o/oauth2/v2/auth";
static NSString *const kGoogleTokenUrl = @"https://oauth2.googleapis.com/token";
static NSString *const kGoogleClientSuffix = @".apps.googleusercontent.com";

// ---------------------------------------------------------------- 도우미

static NSString *fab_base64url(NSData *data) {
	NSString *s = [data base64EncodedStringWithOptions:0];
	s = [s stringByReplacingOccurrencesOfString:@"+" withString:@"-"];
	s = [s stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
	return [s stringByReplacingOccurrencesOfString:@"=" withString:@""];
}

static NSString *fab_random_urlsafe(size_t bytes) {
	NSMutableData *data = [NSMutableData dataWithLength:bytes];
	if (SecRandomCopyBytes(kSecRandomDefault, bytes, data.mutableBytes) != errSecSuccess) {
		return nil;
	}
	return fab_base64url(data);
}

static NSString *fab_s256(NSString *verifier) {
	NSData *in = [verifier dataUsingEncoding:NSASCIIStringEncoding];
	unsigned char digest[CC_SHA256_DIGEST_LENGTH];
	CC_SHA256(in.bytes, (CC_LONG)in.length, digest);
	return fab_base64url([NSData dataWithBytes:digest length:CC_SHA256_DIGEST_LENGTH]);
}

// application/x-www-form-urlencoded 값 (RFC 3986 unreserved 만 그대로)
static NSString *fab_form_escape(NSString *s) {
	NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
			@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
	return [s stringByAddingPercentEncodingWithAllowedCharacters:allowed];
}

static NSString *fab_query_value(NSURL *url, NSString *name) {
	NSURLComponents *c = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
	for (NSURLQueryItem *item in c.queryItems) {
		if ([item.name isEqualToString:name]) {
			return item.value;
		}
	}
	return nil;
}

static UIWindow *fab_key_window() {
	UIWindow *fallback = nil;
	for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
		if (![scene isKindOfClass:[UIWindowScene class]]) {
			continue;
		}
		for (UIWindow *w in ((UIWindowScene *)scene).windows) {
			if (w.isKeyWindow) {
				return w;
			}
			if (fallback == nil) {
				fallback = w;
			}
		}
	}
	if (fallback == nil) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
		fallback = UIApplication.sharedApplication.keyWindow;
		if (fallback == nil) {
			fallback = UIApplication.sharedApplication.windows.firstObject;
		}
#pragma clang diagnostic pop
	}
	return fallback;
}

// ---------------------------------------------------------------- 로그인 한 번 (컨트롤러·세션·델리게이트를 끝까지 붙잡는다)

@interface FabAuthRunner : NSObject <ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, ASWebAuthenticationPresentationContextProviding>
@property(nonatomic, copy) FabDoneBlock done;
@property(nonatomic, strong) ASAuthorizationController *controller;
@property(nonatomic, strong) ASWebAuthenticationSession *session;
@property(nonatomic, strong) NSURLSessionDataTask *task;
@property(nonatomic, assign) BOOL finished;
- (void)finishOk:(BOOL)ok token:(NSString *)token code:(NSString *)code;
- (void)finishOk:(BOOL)ok token:(NSString *)token code:(NSString *)code authCode:(NSString *)authCode;
@end

@implementation FabAuthRunner

- (void)finishOk:(BOOL)ok token:(NSString *)token code:(NSString *)code {
	[self finishOk:ok token:token code:code authCode:@""];
}

- (void)finishOk:(BOOL)ok token:(NSString *)token code:(NSString *)code authCode:(NSString *)authCode {
	// 어느 스레드에서 와도 메인 큐에서 한 번만 끝낸다.
	dispatch_async(dispatch_get_main_queue(), ^{
		if (self.finished) {
			return;
		}
		self.finished = YES;
		FabDoneBlock cb = self.done;
		self.done = nil;
		self.controller = nil;
		self.session = nil;
		self.task = nil;
		if (cb) {
			cb(ok, token ?: @"", code ?: @"", authCode ?: @"");
		}
	});
}

- (void)fail:(NSString *)reason {
	NSLog(@"FabSocialAuth: %@", reason);
	[self finishOk:NO token:@"" code:kFailed];
}

// ASAuthorizationControllerDelegate
- (void)authorizationController:(ASAuthorizationController *)controller didCompleteWithAuthorization:(ASAuthorization *)authorization {
	id cred = authorization.credential;
	if (![cred isKindOfClass:[ASAuthorizationAppleIDCredential class]]) {
		[self fail:[NSString stringWithFormat:@"apple: unexpected credential %@", NSStringFromClass([cred class])]];
		return;
	}
	ASAuthorizationAppleIDCredential *apple = (ASAuthorizationAppleIDCredential *)cred;
	NSData *tokenData = apple.identityToken;
	NSString *token = tokenData ? [[NSString alloc] initWithData:tokenData encoding:NSUTF8StringEncoding] : nil;
	if (token.length == 0) {
		[self fail:@"apple: no identityToken"];
		return;
	}
	// 인가 코드 (5분·한 번). 없으면 "" — 로그인은 그대로 되고 서버는 토큰을 받아 두지 못한다 (244 §2)
	NSData *codeData = apple.authorizationCode;
	NSString *authCode = codeData ? [[NSString alloc] initWithData:codeData encoding:NSUTF8StringEncoding] : nil;
	[self finishOk:YES token:token code:@"" authCode:authCode ?: @""];
}

- (void)authorizationController:(ASAuthorizationController *)controller didCompleteWithError:(NSError *)error {
	if ([error.domain isEqualToString:ASAuthorizationErrorDomain] && error.code == ASAuthorizationErrorCanceled) {
		[self finishOk:NO token:@"" code:kCancelled];
		return;
	}
	[self fail:[NSString stringWithFormat:@"apple: %@", error]];
}

// ASAuthorizationControllerPresentationContextProviding
- (ASPresentationAnchor)presentationAnchorForAuthorizationController:(ASAuthorizationController *)controller {
	return fab_key_window();
}

// ASWebAuthenticationPresentationContextProviding
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session {
	return fab_key_window();
}

- (void)startApple:(NSString *)nonce {
	ASAuthorizationAppleIDProvider *provider = [[ASAuthorizationAppleIDProvider alloc] init];
	ASAuthorizationAppleIDRequest *request = [provider createRequest];
	request.requestedScopes = @[]; // 이메일·이름 받지 않음 (181 §2)
	request.nonce = nonce; // 원문 그대로 (서버가 토큰의 nonce와 원문 비교, 181 §4)
	ASAuthorizationController *controller = [[ASAuthorizationController alloc] initWithAuthorizationRequests:@[ request ]];
	controller.delegate = self;
	controller.presentationContextProvider = self;
	self.controller = controller;
	[controller performRequests];
}

- (void)startGoogle:(NSString *)clientId nonce:(NSString *)nonce {
	if (![clientId hasSuffix:kGoogleClientSuffix] || clientId.length <= kGoogleClientSuffix.length) {
		[self fail:[NSString stringWithFormat:@"google: bad client id '%@'", clientId]];
		return;
	}
	NSString *prefix = [clientId substringToIndex:clientId.length - kGoogleClientSuffix.length];
	NSString *scheme = [@"com.googleusercontent.apps." stringByAppendingString:prefix];
	NSString *redirect = [scheme stringByAppendingString:@":/oauth2redirect"];
	NSString *verifier = fab_random_urlsafe(32); // 43자
	NSString *state = fab_random_urlsafe(16);
	if (verifier == nil || state == nil) {
		[self fail:@"google: SecRandomCopyBytes failed"];
		return;
	}

	NSURLComponents *comps = [NSURLComponents componentsWithString:kGoogleAuthUrl];
	comps.queryItems = @[
		[NSURLQueryItem queryItemWithName:@"client_id" value:clientId],
		[NSURLQueryItem queryItemWithName:@"response_type" value:@"code"],
		[NSURLQueryItem queryItemWithName:@"scope" value:@"openid"],
		[NSURLQueryItem queryItemWithName:@"redirect_uri" value:redirect],
		[NSURLQueryItem queryItemWithName:@"code_challenge" value:fab_s256(verifier)],
		[NSURLQueryItem queryItemWithName:@"code_challenge_method" value:@"S256"],
		[NSURLQueryItem queryItemWithName:@"nonce" value:nonce],
		[NSURLQueryItem queryItemWithName:@"state" value:state],
	];
	NSURL *authUrl = comps.URL;
	if (authUrl == nil) {
		[self fail:@"google: could not build auth url"];
		return;
	}

	__weak FabAuthRunner *weakSelf = self;
	ASWebAuthenticationSession *session = [[ASWebAuthenticationSession alloc]
					initWithURL:authUrl
			  callbackURLScheme:scheme
			  completionHandler:^(NSURL *callbackURL, NSError *error) {
				  FabAuthRunner *me = weakSelf;
				  if (me == nil) {
					  return;
				  }
				  if (error != nil) {
					  if ([error.domain isEqualToString:ASWebAuthenticationSessionErrorDomain] && error.code == ASWebAuthenticationSessionErrorCodeCanceledLogin) {
						  [me finishOk:NO token:@"" code:kCancelled];
					  } else {
						  [me fail:[NSString stringWithFormat:@"google: web session %@", error]];
					  }
					  return;
				  }
				  if (callbackURL == nil) {
					  [me fail:@"google: no callback url"];
					  return;
				  }
				  NSString *err = fab_query_value(callbackURL, @"error");
				  if (err != nil) {
					  [me fail:[NSString stringWithFormat:@"google: auth error %@", err]];
					  return;
				  }
				  if (![fab_query_value(callbackURL, @"state") isEqualToString:state]) {
					  [me fail:@"google: state mismatch"];
					  return;
				  }
				  NSString *code = fab_query_value(callbackURL, @"code");
				  if (code.length == 0) {
					  [me fail:@"google: no code in callback"];
					  return;
				  }
				  [me exchangeCode:code clientId:clientId verifier:verifier redirect:redirect];
			  }];
	session.presentationContextProvider = self;
	session.prefersEphemeralWebBrowserSession = NO;
	self.session = session;
	if (![session start]) {
		[self fail:@"google: web session did not start"];
	}
}

- (void)exchangeCode:(NSString *)code clientId:(NSString *)clientId verifier:(NSString *)verifier redirect:(NSString *)redirect {
	NSString *body = [NSString stringWithFormat:@"code=%@&client_id=%@&code_verifier=%@&grant_type=authorization_code&redirect_uri=%@",
			fab_form_escape(code), fab_form_escape(clientId), fab_form_escape(verifier), fab_form_escape(redirect)];
	NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kGoogleTokenUrl]];
	req.HTTPMethod = @"POST";
	[req setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
	req.HTTPBody = [body dataUsingEncoding:NSUTF8StringEncoding];

	__weak FabAuthRunner *weakSelf = self;
	NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:req
															   completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
																   FabAuthRunner *me = weakSelf;
																   if (me == nil) {
																	   return;
																   }
																   if (error != nil) {
																	   [me fail:[NSString stringWithFormat:@"google: token request %@", error]];
																	   return;
																   }
																   NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
																   NSString *text = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"";
																   if (status != 200) {
																	   [me fail:[NSString stringWithFormat:@"google: token HTTP %ld %@", (long)status, text]];
																	   return;
																   }
																   id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
																   id idToken = [json isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)json)[@"id_token"] : nil;
																   if (![idToken isKindOfClass:[NSString class]] || [idToken length] == 0) {
																	   [me fail:@"google: no id_token in token response"];
																	   return;
																   }
																   [me finishOk:YES token:idToken code:@""];
															   }];
	self.task = task;
	[task resume];
}

@end

// ---------------------------------------------------------------- Godot 쪽

class FabSocialAuth : public Object {
	GDCLASS(FabSocialAuth, Object);

protected:
	static void _bind_methods();

public:
	void signInApple(const String &p_nonce);
	void signInGoogle(const String &p_client_id, const String &p_nonce);

private:
	void _emit_later(bool p_ok, NSString *p_token, NSString *p_code, NSString *p_auth_code);
	FabAuthRunner *_begin();
};

static FabSocialAuth *fab_singleton = nullptr;
static FabAuthRunner *fab_current = nil; // 진행 중인 로그인 (끝날 때까지 강한 참조)

static NSString *fab_ns(const String &s) {
	return [NSString stringWithUTF8String:s.utf8().get_data()];
}

void FabSocialAuth::_bind_methods() {
	ClassDB::bind_method(D_METHOD("signInApple", "nonce"), &FabSocialAuth::signInApple);
	ClassDB::bind_method(D_METHOD("signInGoogle", "clientId", "nonce"), &FabSocialAuth::signInGoogle);
	ADD_SIGNAL(MethodInfo("sign_in_done",
			PropertyInfo(Variant::BOOL, "ok"),
			PropertyInfo(Variant::STRING, "token"),
			PropertyInfo(Variant::STRING, "code"),
			PropertyInfo(Variant::STRING, "auth_code")));
}

void FabSocialAuth::_emit_later(bool p_ok, NSString *p_token, NSString *p_code, NSString *p_auth_code) {
	String token = String::utf8(p_token.UTF8String);
	String code = String::utf8(p_code.UTF8String);
	String auth_code = String::utf8(p_auth_code.UTF8String);
	call_deferred("emit_signal", "sign_in_done", p_ok, token, code, auth_code);
}

// 진행 중이면 BUSY를 보내고 nil. 아니면 새 runner.
FabAuthRunner *FabSocialAuth::_begin() {
	if (fab_current != nil) {
		_emit_later(false, @"", kBusy, @"");
		return nil;
	}
	FabAuthRunner *runner = [[FabAuthRunner alloc] init];
	FabSocialAuth *self_obj = this;
	runner.done = ^(BOOL ok, NSString *token, NSString *code, NSString *authCode) {
		fab_current = nil;
		if (fab_singleton == self_obj) {
			self_obj->_emit_later(ok, token, code, authCode);
		}
	};
	fab_current = runner;
	return runner;
}

void FabSocialAuth::signInApple(const String &p_nonce) {
	FabAuthRunner *runner = _begin();
	if (runner == nil) {
		return;
	}
	NSString *nonce = fab_ns(p_nonce);
	dispatch_block_t start = ^{
		[runner startApple:nonce];
	};
	if (NSThread.isMainThread) {
		start();
	} else {
		dispatch_async(dispatch_get_main_queue(), start);
	}
}

void FabSocialAuth::signInGoogle(const String &p_client_id, const String &p_nonce) {
	FabAuthRunner *runner = _begin();
	if (runner == nil) {
		return;
	}
	NSString *clientId = fab_ns(p_client_id);
	NSString *nonce = fab_ns(p_nonce);
	dispatch_block_t start = ^{
		[runner startGoogle:clientId nonce:nonce];
	};
	if (NSThread.isMainThread) {
		start();
	} else {
		dispatch_async(dispatch_get_main_queue(), start);
	}
}

#endif // TARGET_OS_IOS

// ---------------------------------------------------------------- 등록

#if TARGET_OS_IOS
// fab_billing.mm (결제 싱글톤 FabBilling)
void fab_billing_register();
void fab_billing_unregister();
// fab_review.mm (스토어 평가 싱글톤 FabReview)
void fab_review_register();
void fab_review_unregister();
// fab_analytics.mm (앱 이용 분석 싱글톤 FabAnalytics — Firebase)
void fab_analytics_register();
void fab_analytics_unregister();
// fab_notify.mm (로컬 알림 싱글톤 FabNotify — 343 §5-2)
void fab_notify_register();
void fab_notify_unregister();
#endif

static void fab_social_auth_initialize(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
#if TARGET_OS_IOS
	GDREGISTER_CLASS(FabSocialAuth);
	fab_singleton = memnew(FabSocialAuth);
	Engine::get_singleton()->register_singleton("FabSocialAuth", fab_singleton);
	fab_billing_register();
	fab_review_register();
	fab_analytics_register();
	fab_notify_register();
#endif
}

static void fab_social_auth_uninitialize(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
#if TARGET_OS_IOS
	fab_notify_unregister();
	fab_analytics_unregister();
	fab_review_unregister();
	fab_billing_unregister();
	if (fab_singleton != nullptr) {
		Engine::get_singleton()->unregister_singleton("FabSocialAuth");
		FabSocialAuth *obj = fab_singleton;
		fab_singleton = nullptr;
		memdelete(obj);
	}
#endif
}

extern "C" {
GDExtensionBool GDE_EXPORT fab_social_auth_init(GDExtensionInterfaceGetProcAddress p_get_proc_address, GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(fab_social_auth_initialize);
	init_obj.register_terminator(fab_social_auth_uninitialize);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
