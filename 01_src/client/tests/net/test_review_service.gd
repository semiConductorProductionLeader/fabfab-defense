extends GutTest
## 구현사항 313 §3~§5: ReviewService 주소·플랫폼 고르기, NativeReview가 플러그인(가짜)의 requestReview를 부른다


class FakePlugin extends Object:
	signal review_done(ok: bool, code: String)
	var calls := 0

	func requestReview() -> void:
		calls += 1


class SilentPlugin extends Object:  # iOS: 신호 없음
	var calls := 0

	func requestReview() -> void:
		calls += 1


func _svc(os_name: String) -> ReviewService:
	var s := ReviewService.new()
	s.os_name = os_name
	return s


## iOS: App Store 평가 쓰기 https 하나 (291 §5-1 앱 id)
func test_ios_store_url() -> void:
	var s := _svc("iOS")
	assert_eq(s.store_urls(), ["https://apps.apple.com/app/id" + AppUpdate.IOS_APP_ID + "?action=write-review"])
	assert_true(s.available())


## 안드로이드: market → https 대체
func test_android_store_urls() -> void:
	var s := _svc("Android")
	assert_eq(s.store_urls(), ["market://details?id=" + AppUpdate.ANDROID_PACKAGE,
		"https://play.google.com/store/apps/details?id=" + AppUpdate.ANDROID_PACKAGE])
	assert_true(s.available())


## 데스크톱·에디터: 주소 없음 → 줄 없음, 요청은 로그만
func test_desktop_has_nothing() -> void:
	for os_name in ["macOS", "Windows", "Linux", "Web"]:
		var s := _svc(os_name)
		assert_eq(s.store_urls(), [], os_name)
		assert_false(s.available(), os_name)
		assert_eq(s.open_store_page(), "", os_name)
	_svc("macOS").request_review()  # 아무 일도 없다
	pass_test("요청은 로그만")


## open_store_page: OK일 때까지 차례로
func test_open_store_page_falls_back() -> void:
	var s := _svc("Android")
	var tried: Array[String] = []
	s.open_url = func(u: String) -> Error:
		tried.append(u)
		return ERR_UNAVAILABLE if u.begins_with("market://") else OK
	assert_eq(s.open_store_page(), "https://play.google.com/store/apps/details?id=" + AppUpdate.ANDROID_PACKAGE)
	assert_eq(tried.size(), 2)
	s.open_url = func(_u: String) -> Error: return OK
	assert_eq(s.open_store_page(), "market://details?id=" + AppUpdate.ANDROID_PACKAGE, "첫 것이 열리면 거기서 끝")
	s.open_url = func(_u: String) -> Error: return FAILED
	assert_eq(s.open_store_page(), "", "둘 다 실패")


## 싱글톤 FabReview가 없으면 기본 서비스
func test_for_platform_without_singleton() -> void:
	assert_false(Engine.has_singleton(ReviewService.SINGLETON))
	var s := ReviewService.for_platform()
	assert_false(s is NativeReview)
	assert_false(s is FakeReview)


## NativeReview: 플러그인 requestReview, review_done 기록
func test_native_calls_plugin() -> void:
	var p := FakePlugin.new()
	var n := NativeReview.new(p)
	n.os_name = "Android"
	n.request_review()
	n.request_review()
	assert_eq(p.calls, 2)
	assert_eq(n.last_done, {})
	p.review_done.emit(false, "NO_ACTIVITY")
	assert_eq(n.last_done, {"ok": false, "code": "NO_ACTIVITY"})
	p.review_done.emit(true, "")
	assert_eq(n.last_done, {"ok": true, "code": ""})
	assert_true(n.available(), "주소는 플랫폼 것")
	p.free()


## iOS 싱글톤에는 신호가 없다 — 연결하지 않고도 된다
func test_native_without_signal() -> void:
	var p := SilentPlugin.new()
	var n := NativeReview.new(p)
	n.request_review()
	assert_eq(p.calls, 1)
	p.free()


## FakeReview: 기록만, 기본은 줄 없음
func test_fake() -> void:
	var f := FakeReview.new()
	f.os_name = "macOS"
	assert_false(f.available())
	f.request_review()
	assert_eq(f.requests, 1)
	assert_eq(f.open_store_page(), "fake://store/review")
	assert_eq(f.opened, ["fake://store/review"])
	f.os_name = "iOS"
	assert_eq(f.open_store_page(), "https://apps.apple.com/app/id" + AppUpdate.IOS_APP_ID + "?action=write-review", "플랫폼 주소가 있으면 그것")
	f.available_override = true
	assert_true(f.available())
