class_name ReviewService
extends RefCounted
## 스토어 평가 (구현사항 313 §3): OS 앱 안 평가 창 요청 + 스토어 평가 쓰기 쪽 열기.
## 기본 구현 = 플러그인이 없는 빌드(에디터·맥·에뮬레이터): 요청은 로그만, 스토어 주소는 플랫폼이 맞으면 연다.
## 진짜 = NativeReview (싱글톤 FabReview — iOS fab_social_auth 확장 §4, 안드로이드 플러그인 §5), 가짜 = FakeReview.

const SINGLETON := "FabReview"

## 이 기기 OS 이름 (OS.get_name(), 테스트가 바꾼다)
var os_name := OS.get_name()
## 주소 열기 (url) -> Error. 기본 OS.shell_open (테스트가 바꾼다)
var open_url: Callable = func(url: String) -> Error: return OS.shell_open(url)


## OS 평가 창을 요청한다. 띄울지는 OS가 정한다 (iOS 1년 3번, 구글 할당량)
func request_review() -> void:
	print("ReviewService: 이 빌드(%s)에는 평가 창이 없다" % os_name)


## 스토어 평가 쓰기 주소 (앞부터 열어 본다). 에디터·데스크톱은 빈 배열 (291 §5-1의 앱 id·패키지 그대로)
func store_urls() -> Array:
	match AppUpdate.platform(os_name):
		"ios":
			# itms-apps: 는 canOpenURL에 막힐 수 있다 (292 §3) — https 하나, iOS가 App Store 앱으로 연다
			return ["https://apps.apple.com/app/id" + AppUpdate.IOS_APP_ID + "?action=write-review"]
		"android":
			return ["market://details?id=" + AppUpdate.ANDROID_PACKAGE,
				"https://play.google.com/store/apps/details?id=" + AppUpdate.ANDROID_PACKAGE]
	return []


## 설정 창에 "평가 남기기" 줄을 보이나 (313 §6)
func available() -> bool:
	return not store_urls().is_empty()


## 스토어 평가 쓰기 쪽을 연다. open_url이 OK일 때까지 차례로. 연 주소, 없으면 ""
func open_store_page() -> String:
	for u: String in store_urls():
		if open_url.call(u) == OK:
			return u
	printerr("ReviewService: 스토어를 열지 못함 ", store_urls())
	return ""


## 313 §3: 싱글톤 FabReview가 있으면 진짜, 없으면 기본 (로그만)
static func for_platform() -> ReviewService:
	if Engine.has_singleton(SINGLETON):
		return NativeReview.new(Engine.get_singleton(SINGLETON))
	return ReviewService.new()
